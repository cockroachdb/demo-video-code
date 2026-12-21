package main

import (
	"bufio"
	"context"
	"fmt"
	"log"
	"os"
	"strings"

	"github.com/jackc/pgx/v5/pgxpool"
	_ "github.com/jackc/pgx/v5/stdlib"
	"github.com/openai/openai-go/v3"
	"github.com/tmc/langchaingo/llms"
	openaiLLM "github.com/tmc/langchaingo/llms/openai"
	"github.com/tmc/langchaingo/prompts"
)

func main() {
	log.SetFlags(0)

	databaseURL, ok := os.LookupEnv("DATABASE_URL")
	if !ok {
		log.Fatalf("missing DATABASE_URL env var")
	}

	db, err := pgxpool.New(context.Background(), databaseURL)
	if err != nil {
		log.Fatalf("error connecting to the database: %v", err)
	}
	defer db.Close()

	client := openai.NewClient()

	inputLoop(client, db)
}

type trade struct {
	action           string
	quantity         float64
	note             string
	realizedPNL      float64
	returnPercentage float64
}

func inputLoop(client openai.Client, db *pgxpool.Pool) {
	reader := bufio.NewReader(os.Stdin)

	for {
		fmt.Print("\n> ")
		line, _ := reader.ReadString('\n')
		line = strings.ReplaceAll(line, "\n", "")

		notesEmbedding, err := embedNotes(client, line)
		if err != nil {
			log.Fatalf("error embedding notes: %v", err)
		}

		similarTrades, err := getSimilarTrades(context.Background(), db, notesEmbedding)
		if err != nil {
			log.Fatalf("error fetching trades: %v", err)
		}

		var contextBuilder strings.Builder
		for i, t := range similarTrades {
			fmt.Fprintf(&contextBuilder, "%d. Action: %s | Qty: %.2f | Result: %.2f%% ROI | Note: %q\n",
				i+1, t.action, t.quantity, t.returnPercentage, t.note)
		}
		trendContext := contextBuilder.String()

		promptTemplate := prompts.NewPromptTemplate(
			`You are a strict Risk Manager for a commodities trading desk. 
The user is proposing a new trade.
Based *only* on the historical performance of similar trades below, evaluate their rationale.

HISTORICAL PRECEDENTS (Matched by sentiment):
{{.context}}

PROPOSED TRADE RATIONALE: "{{.question}}"

TASK:
Analyze if this rationale historically leads to profit or loss. Warn the trader if similar thoughts have led to losses.`,
			[]string{"context", "question"},
		)

		promptStr, err := promptTemplate.Format(map[string]interface{}{
			"context":  trendContext,
			"question": line,
		})
		if err != nil {
			log.Fatalf("error parsing prompt template: %v", err)
		}

		llm, err := openaiLLM.New(openaiLLM.WithModel("gpt-6-luna"))
		if err != nil {
			log.Fatalf("error connecting to LLM: %v", err)
		}

		completion, err := llm.Call(context.Background(), promptStr, llms.WithTemperature(1))
		if err != nil {
			log.Fatalf("error calling llm: %v", err)
		}

		fmt.Println(completion)
	}
}

func embedNotes(client openai.Client, note string) ([]float64, error) {
	resp, err := client.Embeddings.New(
		context.Background(),
		openai.EmbeddingNewParams{
			Model: openai.EmbeddingModel("text-embedding-3-small"),
			Input: openai.EmbeddingNewParamsInputUnion{
				OfString: openai.String(note),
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

func getSimilarTrades(ctx context.Context, db *pgxpool.Pool, embeddedNotes []float64) ([]trade, error) {
	const stmt = `SELECT 
                  t.action,
                  t.quantity,
                  t.notes AS past_note,
                  p.realized_pnl,
                  p.return_pct
                FROM trade t
                JOIN pnl p ON t.id = p.trade_id
                ORDER BY t.notes_vec <=> $1 ASC 
                LIMIT 5;`

	values := make([]string, len(embeddedNotes))
	for i, v := range embeddedNotes {
		values[i] = fmt.Sprintf("%f", v)
	}
	vectorString := "[" + strings.Join(values, ",") + "]"

	rows, err := db.Query(ctx, stmt, vectorString)
	if err != nil {
		return nil, fmt.Errorf("running query: %w", err)
	}
	defer rows.Close()

	var trades []trade
	for rows.Next() {
		var t trade
		if err := rows.Scan(&t.action, &t.quantity, &t.note, &t.realizedPNL, &t.returnPercentage); err != nil {
			return nil, fmt.Errorf("scanning row: %w", err)
		}
		trades = append(trades, t)
	}

	if err := rows.Err(); err != nil {
		return nil, fmt.Errorf("iterating rows: %w", err)
	}

	if len(trades) == 0 {
		return nil, fmt.Errorf("no similar trades found in history")
	}

	return trades, nil
}
