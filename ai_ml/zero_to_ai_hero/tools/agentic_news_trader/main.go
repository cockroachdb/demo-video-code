package main

import (
	"context"
	"encoding/json"
	"fmt"
	"log"
	"os"
	"strings"

	"github.com/fatih/color"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/openai/openai-go/v3"
	"github.com/samber/lo"
	"github.com/segmentio/kafka-go"
)

var (
	yellow = color.New(color.FgYellow).SprintFunc()
	red    = color.New(color.FgRed).SprintFunc()
	cyan   = color.New(color.FgCyan).SprintFunc()
	green  = color.New(color.FgGreen).SprintFunc()
)

func main() {
	log.SetFlags(0)

	databaseURL, ok := os.LookupEnv("DATABASE_URL")
	if !ok {
		log.Fatalf("missing DATABASE_URL env var")
	}

	client := openai.NewClient()

	db, err := pgxpool.New(context.Background(), databaseURL)
	if err != nil {
		log.Fatalf("error connecting to database: %v", err)
	}
	defer db.Close()

	reader := kafka.NewReader(kafka.ReaderConfig{
		Brokers: []string{"localhost:9092"},
		Topic:   "news_feed",
		GroupID: "ai-news-feed-trader",
	})

	log.Println("agent listening for news updates...")

	listen(&client, db, reader)
}

type NewsFeedEvent struct {
	ID         string `json:"id"`
	SecurityID string `json:"security_id"`
	Headline   string `json:"headline"`
}

func listen(client *openai.Client, db *pgxpool.Pool, reader *kafka.Reader) {
	for {
		m, err := reader.FetchMessage(context.Background())
		if err != nil {
			log.Printf("error reading kafka message: %v", err)
			continue
		}

		var e NewsFeedEvent
		if err := json.Unmarshal(m.Value, &e); err != nil {
			log.Printf("error parsing newsfeed: %v", err)
			continue
		}

		headlineEmbedding, err := generateEmbedding(client, e)
		if err != nil {
			log.Printf("error embedding newsfeed headline: %v", err)
			continue
		}

		if err = placeTrade(context.Background(), client, db, e, headlineEmbedding); err != nil {
			log.Printf("error placing trade: %v", err)
			continue
		}

		if err = reader.CommitMessages(context.Background(), m); err != nil {
			log.Printf("error committing message: %v", err)
		}
	}
}

func generateEmbedding(client *openai.Client, e NewsFeedEvent) ([]float64, error) {
	resp, err := client.Embeddings.New(
		context.Background(),
		openai.EmbeddingNewParams{
			Model: openai.EmbeddingModel("text-embedding-3-small"),
			Input: openai.EmbeddingNewParamsInputUnion{
				OfString: openai.String(e.Headline),
			},
		},
	)
	if err != nil {
		return nil, fmt.Errorf("generating embedding: %w", err)
	}

	if len(resp.Data) == 0 {
		return nil, fmt.Errorf("no embeddings returned")
	}

	return resp.Data[0].Embedding, nil
}

func placeTrade(ctx context.Context, ai *openai.Client, db *pgxpool.Pool, e NewsFeedEvent, headlineEmbedding []float64) error {
	log.Printf("Analyzing headline: %s", e.Headline)

	historicalContext, err := fetchHistoricTrades(ctx, db, e.SecurityID, headlineEmbedding)
	if err != nil {
		return fmt.Errorf("fetching historic trades: %w", err)
	}

	printHistoricalContext(historicalContext)

	system := `You are an automated trading agent.
	           Analyze the current news headline against similar historical trades.
	           If the history suggests a high probability of profit, propose a trade execution
	           using the propose_trade tool. If no trade is warranted, do not call the tool.
	           Pass the Security ID given in the prompt as the security_id argument.`

	userPrompt := buildUserPrompt(e.SecurityID, e.Headline, historicalContext)

	tradeTool := openai.ChatCompletionFunctionTool(openai.FunctionDefinitionParam{
		Name:        "propose_trade",
		Description: openai.String("Propose a new trade execution based on market analysis."),
		Parameters: openai.FunctionParameters{
			"type": "object",
			"properties": map[string]any{
				"security_id": map[string]any{
					"type":        "string",
					"format":      "uuid",
					"description": "The UUID of the security to trade.",
				},
				"action": map[string]any{
					"type": "string",
					"enum": []string{"buy", "sell"},
				},
				"unit": map[string]any{
					"type": "string",
					"enum": []string{"oz", "kg", "tn"},
				},
				"quantity": map[string]any{
					"type":        "number",
					"description": "Decimal amount of units to trade.",
				},
				"price_per_unit": map[string]any{
					"type":        "number",
					"description": "Target price per unit.",
				},
				"rationale": map[string]any{
					"type":        "string",
					"description": "Explanation of why this trade matches historical success.",
				},
			},
			"required": []string{"security_id", "action", "unit", "quantity", "price_per_unit"},
		},
	})

	noTradeTool := openai.ChatCompletionFunctionTool(openai.FunctionDefinitionParam{
		Name:        "no_trade",
		Description: openai.String("Explain why no trade should be placed for this headline."),
		Parameters: openai.FunctionParameters{
			"type": "object",
			"properties": map[string]any{
				"reason": map[string]any{
					"type":        "string",
					"description": "Clear, specific reason a trade is not warranted, grounded in the headline and historical context.",
				},
			},
			"required": []string{"reason"},
		},
	})

	resp, err := ai.Chat.Completions.New(ctx, openai.ChatCompletionNewParams{
		Model:           openai.ChatModel("gpt-6-luna"),
		ReasoningEffort: openai.ReasoningEffort("none"),
		Messages: []openai.ChatCompletionMessageParamUnion{
			openai.SystemMessage(system),
			openai.UserMessage(userPrompt),
		},
		Tools: []openai.ChatCompletionToolUnionParam{
			tradeTool,
			noTradeTool,
		},
	})
	if err != nil {
		return fmt.Errorf("ai call failed: %w", err)
	}

	if len(resp.Choices) == 0 || len(resp.Choices[0].Message.ToolCalls) == 0 {
		log.Println("agent decided not to trade based on this news.")
		return nil
	}

	for _, tc := range resp.Choices[0].Message.ToolCalls {
		switch tc.Function.Name {
		case "no_trade":
			var args struct {
				Reason string `json:"reason"`
			}
			if err := json.Unmarshal([]byte(tc.Function.Arguments), &args); err != nil {
				log.Printf("Error parsing no_trade arguments: %v", err)
				return nil
			}
			log.Println(yellow("agent decided not to trade:"))
			log.Printf("\tReason: %s", args.Reason)
			return nil

		case "propose_trade":
			var args insert
			if err := json.Unmarshal([]byte(tc.Function.Arguments), &args); err != nil {
				log.Printf("Error parsing trade arguments: %v", err)
				continue
			}

			total := args.Quantity * args.PricePerUnit

			log.Println(green("PROPOSING TRADE:"))
			log.Printf("\tSecurity: %s", e.SecurityID)
			log.Printf("\tAction:   %s %f %s @ $%f", args.Action, args.Quantity, args.Unit, args.PricePerUnit)
			log.Printf("\tTotal:    $%.2f", total)
			log.Printf("\tReason:   %s", args.Rationale)

			if err := insertTrade(ctx, db, args, e, headlineEmbedding); err != nil {
				log.Printf("Failed to insert trade: %v", err)
			}

		default:
			log.Printf("ignoring tool: %s", tc.Function.Name)
		}
	}

	return nil
}

func printHistoricalContext(tcs []tradeContext) {
	for _, tc := range tcs {
		log.Printf(
			"[%s] - %s - %s\n",
			cyan(tc.securityID),
			green(fmt.Sprintf("%0.2f", tc.pnl)),
			yellow(tc.notes),
		)
	}
}

func buildUserPrompt(securityID, headline string, history []tradeContext) string {
	historyNotes := lo.Map(history, func(tc tradeContext, _ int) string {
		return fmt.Sprintf("- %s (realized P&L: %+.2f)", tc.notes, tc.pnl)
	})

	return fmt.Sprintf(
		"Security ID: %s\n\nCurrent Headline: %s\n\n"+
			"Similar Historical Trades (all closed at a profit, most similar first):\n%s",
		securityID,
		headline,
		strings.Join(historyNotes, "\n"),
	)
}

type tradeContext struct {
	securityID string
	notes      string
	pnl        float64
}

func fetchHistoricTrades(ctx context.Context, db *pgxpool.Pool, securityID string, headlineEmbedding []float64) ([]tradeContext, error) {
	const stmt = `SELECT
									t.security_id,
									t.notes,
									p.realized_pnl
                FROM public.trade t
                JOIN public.pnl p ON t.id = p.trade_id
                WHERE p.realized_pnl > 0
								AND t.security_id = $1
                ORDER BY t.notes_vec <-> $2::VECTOR(1536)
                LIMIT 5`

	values := make([]string, len(headlineEmbedding))
	for i, v := range headlineEmbedding {
		values[i] = fmt.Sprintf("%f", v)
	}
	vectorString := "[" + strings.Join(values, ",") + "]"

	rows, err := db.Query(ctx, stmt, securityID, vectorString)
	if err != nil {
		return nil, fmt.Errorf("performing vector search: %w", err)
	}
	defer rows.Close()

	var contexts []tradeContext
	var tc tradeContext

	for rows.Next() {
		if err := rows.Scan(&tc.securityID, &tc.notes, &tc.pnl); err != nil {
			return nil, fmt.Errorf("scanning row: %w", err)
		}
		contexts = append(contexts, tc)
	}

	if len(contexts) == 0 {
		return nil, fmt.Errorf("no relevant trade history found")
	}

	return contexts, nil
}

type insert struct {
	SecurityID   string  `json:"security_id"`
	Action       string  `json:"action"`
	Unit         string  `json:"unit"`
	Quantity     float64 `json:"quantity"`
	PricePerUnit float64 `json:"price_per_unit"`
	Rationale    string  `json:"rationale"`
}

func insertTrade(ctx context.Context, db *pgxpool.Pool, args insert, e NewsFeedEvent, vec []float64) error {
	const stmt = `INSERT INTO agent_trade (security_id, action, unit, quantity, price_per_unit, rationale, news_feed_id, news_feed_vec) VALUES
								($1, $2, $3, $4, $5, $6, $7, $8::VECTOR(1536))`

	values := make([]string, len(vec))
	for i, v := range vec {
		values[i] = fmt.Sprintf("%f", v)
	}
	vectorString := "[" + strings.Join(values, ",") + "]"

	_, err := db.Exec(ctx, stmt, e.SecurityID, strings.ToLower(args.Action), args.Unit, args.Quantity, args.PricePerUnit, args.Rationale, e.ID, vectorString)
	if err != nil {
		return fmt.Errorf("performing query: %w", err)
	}

	return nil
}
