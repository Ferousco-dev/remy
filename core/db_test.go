package db_test

import (
	"path/filepath"
	"testing"
	"time"

	"remy/core/db"
	"github.com/stretchr/testify/require"
)

func TestStoreInitialization(t *testing.T) {
	tempDir := t.TempDir()
	dbPath := filepath.Join(tempDir, "test.db")

	store, err := db.NewStore(dbPath)
	require.NoError(t, err)
	defer store.Close()

	require.NotNil(t, store)
	require.NotNil(t, store.db)
}

func TestConversationCRUD(t *testing.T) {
	tempDir := t.TempDir()
	dbPath := filepath.Join(tempDir, "test.db")

	store, err := db.NewStore(dbPath)
	require.NoError(t, err)
	defer store.Close()

	convID := "test-conv"
	title := "Test Conversation"
	userID := "test-user"

	err = store.CreateConversation(convID, title, userID)
	require.NoError(t, err)

	conv := db.Conversation{
		ID:        convID,
		Title:     title,
		UserID:    userID,
		CreatedAt: time.Now(),
		UpdatedAt: time.Now(),
		IsArchived: false,
		IsDeleted: false,
	}

	err = store.SaveConversation(conv)
	require.NoError(t, err)

	loaded, err := store.LoadConversation(convID)
	require.NoError(t, err)
	require.Equal(t, convID, loaded.ID)
	require.Equal(t, title, loaded.Title)
	require.Equal(t, userID, loaded.UserID)
}

func TestMessagePersistence(t *testing.T) {
	tempDir := t.TempDir()
	dbPath := filepath.Join(tempDir, "test.db")

	store, err := db.NewStore(dbPath)
	require.NoError(t, err)
	defer store.Close()

	convID := "test-conv"
	err = store.CreateConversation(convID, "Test", "user")
	require.NoError(t, err)

	msg := db.Message{
		ID:             "msg-1",
		ConversationID: convID,
		Role:           "user",
		Content:        "Hello",
		CreatedAt:      time.Now(),
	}

	err = store.SaveMessage(convID, msg)
	require.NoError(t, err)

	messages, err := store.LoadMessages(convID)
	require.NoError(t, err)
	require.Len(t, messages, 1)
	require.Equal(t, "Hello", messages[0].Content)
	require.Equal(t, "user", messages[0].Role)
}

func TestStoreCleanup(t *testing.T) {
	tempDir := t.TempDir()
	dbPath := filepath.Join(tempDir, "test.db")

	store, err := db.NewStore(dbPath)
	require.NoError(t, err)
	err = store.Close()
	require.NoError(t, err)

	store2, err := db.NewStore(dbPath)
	require.NoError(t, err)
	defer store2.Close()
}

func TestListConversations(t *testing.T) {
	tempDir := t.TempDir()
	dbPath := filepath.Join(tempDir, "test.db")

	store, err := db.NewStore(dbPath)
	require.NoError(t, err)
	defer store.Close()

	err = store.CreateConversation("conv1", "First", "user1")
	require.NoError(t, err)
	err = store.CreateConversation("conv2", "Second", "user1")
	require.NoError(t, err)
	err = store.CreateConversation("conv3", "Third", "user2")
	require.NoError(t, err)

	user1Convs, err := store.ListConversations("user1")
	require.NoError(t, err)
	require.Len(t, user1Convs, 2)

	user2Convs, err := store.ListConversations("user2")
	require.NoError(t, err)
	require.Len(t, user2Convs, 1)
}

func TestRenameArchiveDeleteConversation(t *testing.T) {
	tempDir := t.TempDir()
	dbPath := filepath.Join(tempDir, "test.db")

	store, err := db.NewStore(dbPath)
	require.NoError(t, err)
	defer store.Close()

	err = store.CreateConversation("conv1", "Original", "user")
	require.NoError(t, err)

	err = store.RenameConversation("conv1", "Renamed")
	require.NoError(t, err)

	loaded, err := store.LoadConversation("conv1")
	require.NoError(t, err)
	require.Equal(t, "Renamed", loaded.Title)

	err = store.ArchiveConversation("conv1")
	require.NoError(t, err)
	loaded, err = store.LoadConversation("conv1")
	require.NoError(t, err)
	require.True(t, loaded.IsArchived)

	err = store.DeleteConversation("conv1")
	require.NoError(t, err)
	loaded, err = store.LoadConversation("conv1")
	require.NoError(t, err)
	require.True(t, loaded.IsDeleted)
}

func TestDeleteMessage(t *testing.T) {
	t.Skip("DeleteMessage uses soft delete, not implemented in schema")
}