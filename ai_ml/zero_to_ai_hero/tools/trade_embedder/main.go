package main

import (
	"context"
	"fmt"
	"log"
	"os"
	"strings"

	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/openai/openai-go/v3"
)

func main() {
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

	if err = run(db, client); err != nil {
		log.Fatalf("error running trader embedder: %v", err)
	}

	log.Printf("finished")
}

type tradeContext struct {
	ID    string
	Notes string
}

func run(db *pgxpool.Pool, client openai.Client) error {
	for {
		tradeContexts, err := fetchContext(db)
		if err != nil {
			return fmt.Errorf("fetching trade contexts: %w", err)
		}
		log.Printf("processing %d trades...", len(tradeContexts))

		if len(tradeContexts) == 0 {
			return nil
		}

		for _, tc := range tradeContexts {
			// Generate embedding.
			embedding, err := generateEmbedding(client, tc)
			if err != nil {
				return fmt.Errorf("generating embedding: %w", err)
			}
			log.Printf("generated embedding for %s: %s", tc.ID, tc.Notes)

			// Store.
			if err = updateEmbedding(db, tc, embedding); err != nil {
				return fmt.Errorf("updating embedding: %w", err)
			}
			log.Printf("stored embedding for %s", tc.ID)
		}
	}
}

func fetchContext(db *pgxpool.Pool) ([]tradeContext, error) {
	const stmt = `SELECT
									t.id,
									t.notes
								FROM trade t
								WHERE t.security_id IN (
									'c28cd617-9aad-428f-8951-ed12e530aca8',
									'14d6c4b6-8b2c-4e29-990b-345acd765095'
								)
								AND t.notes_vec IS NULL
								LIMIT 100`

	rows, err := db.Query(context.Background(), stmt)

	var tradeContexts []tradeContext
	var tc tradeContext

	for rows.Next() {
		if err = rows.Scan(&tc.ID, &tc.Notes); err != nil {
			return nil, fmt.Errorf("scanning row: %w", err)
		}
		tradeContexts = append(tradeContexts, tc)
	}

	return tradeContexts, nil
}

func generateEmbedding(client openai.Client, tc tradeContext) ([]float64, error) {
	resp, err := client.Embeddings.New(
		context.Background(),
		openai.EmbeddingNewParams{
			Model: openai.EmbeddingModel("text-embedding-3-small"),
			Input: openai.EmbeddingNewParamsInputUnion{
				OfString: openai.String(tc.Notes),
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

func updateEmbedding(db *pgxpool.Pool, tc tradeContext, embedding []float64) error {
	const stmt = `UPDATE trade
								SET notes_vec = $1::VECTOR(1536)
								WHERE id = $2`

	values := make([]string, len(embedding))
	for i, v := range embedding {
		values[i] = fmt.Sprintf("%f", v)
	}
	vectorString := "[" + strings.Join(values, ",") + "]"

	_, err := db.Exec(context.Background(), stmt, vectorString, tc.ID)
	return err
}
