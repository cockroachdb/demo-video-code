package main

import (
	"bufio"
	"context"
	"fmt"
	"log"
	"os"
	"strings"

	"github.com/fatih/color"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/tmc/langchaingo/llms"
	"github.com/tmc/langchaingo/llms/openai"
)

var (
	yellow = color.New(color.FgYellow).SprintFunc()
	red    = color.New(color.FgRed).SprintFunc()
	cyan   = color.New(color.FgCyan).SprintFunc()
	green  = color.New(color.FgGreen).SprintFunc()
)

func main() {
	databaseURL, ok := os.LookupEnv("DATABASE_URL")
	if !ok {
		log.Fatalf("missing DATABASE_URL env var")
	}

	db, err := pgxpool.New(context.Background(), databaseURL)
	if err != nil {
		log.Fatalf("error connecting to database: %v", err)
	}
	defer db.Close()

	inputLoop(db)
}

func inputLoop(db *pgxpool.Pool) {
	reader := bufio.NewReader(os.Stdin)

	for {
		fmt.Print("\n> ")
		line, _ := reader.ReadString('\n')
		line = strings.ReplaceAll(line, "\n", "")

		if err := askQuestion(db, line); err != nil {
			log.Printf("error: %v", err)
			continue
		}
	}
}

func askQuestion(db *pgxpool.Pool, question string) error {
	schemaContext, err := getDBSchema(context.Background(), db)
	if err != nil {
		return fmt.Errorf("reading database schema: %w", err)
	}
	log.Printf("Schema context: %s", cyan(schemaContext))

	generatedSQL, err := generateSQL(context.Background(), schemaContext, question)
	if err != nil {
		return fmt.Errorf("generating sql: %w", err)
	}
	log.Printf("Generated SQL: %s", green(generatedSQL))

	err = executeAndPrint(context.Background(), db, generatedSQL)
	if err != nil {
		log.Fatalf("Execution Error: %v", err)
	}

	return nil
}

func getDBSchema(ctx context.Context, db *pgxpool.Pool) (string, error) {
	tables, err := getTableCreates(ctx, db)
	if err != nil {
		return "", fmt.Errorf("getting tables: %w", err)
	}

	enums, err := getEnumCreates(ctx, db)
	if err != nil {
		return "", fmt.Errorf("getting enums: %w", err)
	}

	return tables + "\n\n" + enums, nil
}

func getEnumCreates(ctx context.Context, db *pgxpool.Pool) (string, error) {
	const stmtFetchEnums = "SELECT name, values FROM [SHOW ENUMS]"

	rows, err := db.Query(ctx, stmtFetchEnums)
	if err != nil {
		return "", err
	}
	defer rows.Close()

	var enums []string
	var name string
	var values []string

	for rows.Next() {
		if err = rows.Scan(&name, &values); err != nil {
			return "", fmt.Errorf("scanning row: %w", err)
		}

		enum := fmt.Sprintf(
			"enum type: %s has values: [%s]",
			name,
			strings.Join(values, ","),
		)
		enums = append(enums, enum)
	}

	return strings.Join(enums, "\n\n"), nil
}

func getTableCreates(ctx context.Context, db *pgxpool.Pool) (string, error) {
	const stmtFetchTables = "SELECT table_name FROM [SHOW TABLES]"

	rows, err := db.Query(ctx, stmtFetchTables)
	if err != nil {
		return "", err
	}
	defer rows.Close()

	var createStatements []string
	var cs string

	for rows.Next() {
		if err = rows.Scan(&cs); err != nil {
			return "", fmt.Errorf("scanning row: %w", err)
		}

		createStatement, err := getTableCreate(ctx, db, cs)
		if err != nil {
			return "", fmt.Errorf("getting table create statement: %w", err)
		}
		createStatements = append(createStatements, createStatement)
	}

	return strings.Join(createStatements, "\n\n"), nil
}

func getTableCreate(ctx context.Context, db *pgxpool.Pool, table string) (string, error) {
	const stmtFetchCreateFmt = "SELECT create_statement FROM [SHOW CREATE TABLE %s]"

	row := db.QueryRow(ctx, fmt.Sprintf(stmtFetchCreateFmt, table))

	var createStatement string
	if err := row.Scan(&createStatement); err != nil {
		return "", fmt.Errorf("scanning row: %w", err)
	}

	return createStatement, nil
}

// generateSQL calls OpenAI to convert text -> SQL
func generateSQL(ctx context.Context, schema string, question string) (string, error) {
	llm, err := openai.New(openai.WithModel("gpt-6-luna"))
	if err != nil {
		return "", err
	}

	prompt := fmt.Sprintf(`
You are an expert CockroachDB Data Analyst.
Given the following database schema, write a single valid CockroachDB SQL query to answer the user's question.

%s

USER QUESTION: "%s"

IMPORTANT RULES:
1. Return ONLY the raw SQL. Do not use Markdown backticks (e.g. no like '''sql).
2. If the user asks about "traits", "behavior", or "personality", use the vector distance operator: embedding <=> $1
3. Parameter $1 is a placeholder for the user's query vector (assume it is injected).
4. Do not explain your reasoning. Just write the SQL.
`, schema, question)

	response, err := llm.Call(ctx, prompt, llms.WithTemperature(1))
	if err != nil {
		return "", err
	}

	// Clean up if the LLM decides to add markdown anyway
	cleaned := strings.TrimSpace(response)
	cleaned = strings.TrimPrefix(cleaned, "```sql")
	cleaned = strings.Trim(cleaned, "```")

	return cleaned, nil
}

func executeAndPrint(ctx context.Context, db *pgxpool.Pool, sql string) error {
	var args []any
	if strings.Contains(sql, "$1") {
		dummyVector := make([]float32, 1536)
		args = append(args, dummyVector)
	}

	rows, err := db.Query(ctx, sql, args...)
	if err != nil {
		return err
	}
	defer rows.Close()

	fieldDescriptions := rows.FieldDescriptions()
	for _, fd := range fieldDescriptions {
		fmt.Printf("%-20s", fd.Name)
	}
	fmt.Println("\n" + strings.Repeat("-", 20*len(fieldDescriptions)))

	for rows.Next() {
		values, err := rows.Values()
		if err != nil {
			return err
		}
		for _, v := range values {
			valStr := fmt.Sprintf("%v", v)
			if len(valStr) > 18 {
				valStr = valStr[:15] + "..."
			}
			fmt.Printf("%-20s", valStr)
		}
		fmt.Println()
	}

	return nil
}
