package db

import (
	"database/sql"
	"time"

	_ "modernc.org/sqlite"
)

type Conversation struct {
	ID         string    `json:"id"`
	Title      string    `json:"title"`
	UserID     string    `json:"user_id"`
	CreatedAt  time.Time `json:"created_at"`
	UpdatedAt  time.Time `json:"updated_at"`
	IsArchived bool      `json:"is_archived"`
	IsDeleted  bool      `json:"is_deleted"`
}

type Message struct {
	ID             string    `json:"id"`
	ConversationID string    `json:"conversation_id"`
	Role           string    `json:"role"`
	Content        string    `json:"content"`
	ToolCallID     string    `json:"tool_call_id,omitempty"`
	ToolResult     string    `json:"tool_result,omitempty"`
	CreatedAt      time.Time `json:"created_at"`
}

type Store struct {
	db  *sql.DB
	path string
}

// migration records an applied migration.
type migration struct {
	version int
	name    string
	up      string
}

var migrations = []migration{
	{
		version: 1,
		name:    "initial_schema",
		up: `
CREATE TABLE IF NOT EXISTS conversations (
    id TEXT PRIMARY KEY,
    title TEXT NOT NULL,
    user_id TEXT NOT NULL,
    created_at TIMESTAMP NOT NULL,
    updated_at TIMESTAMP NOT NULL,
    is_archived BOOLEAN DEFAULT 0,
    is_deleted BOOLEAN DEFAULT 0
);

CREATE TABLE IF NOT EXISTS messages (
    id TEXT PRIMARY KEY,
    conversation_id TEXT NOT NULL,
    role TEXT NOT NULL,
    content TEXT NOT NULL,
    tool_call_id TEXT,
    tool_result TEXT,
    created_at TIMESTAMP NOT NULL,
    FOREIGN KEY (conversation_id) REFERENCES conversations(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS schema_migrations (
    version INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    applied_at TIMESTAMP NOT NULL
);
`,
	},
}

func NewStore(path string) (*Store, error) {
	db, err := sql.Open("sqlite", path)
	if err != nil {
		return nil, err
	}

	if err := applyMigrations(db); err != nil {
		db.Close()
		return nil, err
	}

	return &Store{db: db, path: path}, nil
}

func applyMigrations(db *sql.DB) error {
	for _, m := range migrations {
		var applied int
		err := db.QueryRow(
			"SELECT COUNT(*) FROM schema_migrations WHERE version = ?",
			m.version,
		).Scan(&applied)
		if err != nil {
			return err
		}
		if applied > 0 {
			continue
		}

		tx, err := db.Begin()
		if err != nil {
			return err
		}

		if _, err := tx.Exec(m.up); err != nil {
			tx.Rollback()
			return err
		}

		if _, err := tx.Exec(
			"INSERT INTO schema_migrations (version, name, applied_at) VALUES (?, ?, ?)",
			m.version, m.name, time.Now(),
		); err != nil {
			tx.Rollback()
			return err
		}

		if err := tx.Commit(); err != nil {
			return err
		}
	}
	return nil
}

func (s *Store) Close() {
	s.db.Close()
}

func (s *Store) CreateConversation(id, title, userID string) error {
	_, err := s.db.Exec(`
		INSERT INTO conversations (id, title, user_id, created_at, updated_at)
		VALUES (?, ?, ?, ?, ?)
	`, id, title, userID, time.Now(), time.Now())
	return err
}

func (s *Store) SaveConversation(conversation Conversation) error {
	_, err := s.db.Exec(`
		INSERT INTO conversations (id, title, user_id, created_at, updated_at, is_archived, is_deleted)
		VALUES (?, ?, ?, ?, ?, ?, ?)
		ON CONFLICT(id) DO UPDATE SET
			title = excluded.title,
			user_id = excluded.user_id,
			created_at = excluded.created_at,
			updated_at = excluded.updated_at,
			is_archived = excluded.is_archived,
			is_deleted = excluded.is_deleted
	`, conversation.ID, conversation.Title, conversation.UserID, conversation.CreatedAt, conversation.UpdatedAt, conversation.IsArchived, conversation.IsDeleted)
	return err
}

func (s *Store) LoadConversation(id string) (Conversation, error) {
	var conv Conversation
	err := s.db.QueryRow(`
		SELECT id, title, user_id, created_at, updated_at, is_archived, is_deleted
		FROM conversations
		WHERE id = ?
	`, id).Scan(
		&conv.ID, &conv.Title, &conv.UserID, &conv.CreatedAt, &conv.UpdatedAt, &conv.IsArchived, &conv.IsDeleted,
	)
	return conv, err
}

func (s *Store) ListConversations(userID string) ([]Conversation, error) {
	rows, err := s.db.Query(`
		SELECT id, title, user_id, created_at, updated_at, is_archived, is_deleted
		FROM conversations
		WHERE user_id = ?
		ORDER BY created_at DESC
	`, userID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	var convs []Conversation
	for rows.Next() {
		var conv Conversation
		err := rows.Scan(
			&conv.ID, &conv.Title, &conv.UserID, &conv.CreatedAt, &conv.UpdatedAt, &conv.IsArchived, &conv.IsDeleted,
		)
		if err != nil {
			return nil, err
		}
		convs = append(convs, conv)
	}
	return convs, nil
}

func (s *Store) RenameConversation(id, newTitle string) error {
	_, err := s.db.Exec(`
		UPDATE conversations
		SET title = ?
		WHERE id = ?
	`, newTitle, id)
	return err
}

func (s *Store) ArchiveConversation(id string) error {
	_, err := s.db.Exec(`
		UPDATE conversations
		SET is_archived = 1
		WHERE id = ?
	`, id)
	return err
}

func (s *Store) DeleteConversation(id string) error {
	_, err := s.db.Exec(`
		UPDATE conversations
		SET is_deleted = 1
		WHERE id = ?
	`, id)
	return err
}

func (s *Store) SaveMessage(chatID string, message Message) error {
	_, err := s.db.Exec(`
		INSERT INTO messages (id, conversation_id, role, content, tool_call_id, tool_result, created_at)
		VALUES (?, ?, ?, ?, ?, ?, ?)
	`, message.ID, chatID, message.Role, message.Content, message.ToolCallID, message.ToolResult, message.CreatedAt)
	return err
}

func (s *Store) LoadMessages(chatID string) ([]Message, error) {
	rows, err := s.db.Query(`
		SELECT id, conversation_id, role, content, tool_call_id, tool_result, created_at
		FROM messages
		WHERE conversation_id = ?
		ORDER BY created_at ASC
	`, chatID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	var messages []Message
	for rows.Next() {
		var msg Message
		err := rows.Scan(
			&msg.ID, &msg.ConversationID, &msg.Role, &msg.Content, &msg.ToolCallID, &msg.ToolResult, &msg.CreatedAt,
		)
		if err != nil {
			return nil, err
		}
		messages = append(messages, msg)
	}
	return messages, nil
}

func (s *Store) DeleteMessage(chatID, messageID string) error {
	_, err := s.db.Exec(`
		UPDATE messages
		SET is_deleted = 1
		WHERE conversation_id = ? AND id = ?
	`, chatID, messageID)
	return err
}