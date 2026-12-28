package db

// CRUD interfaces for conversations and messages
type ConversationStore interface {
    CreateConversation(id, title, userID string) error
    SaveConversation(conversation Conversation) error
    LoadConversation(id string) (Conversation, error)
    ListConversations(userID string) ([]Conversation, error)
    RenameConversation(id, newTitle string) error
    ArchiveConversation(id string) error
    DeleteConversation(id string) error
}

type MessageStore interface {
    SaveMessage(chatID string, message Message) error
    LoadMessages(chatID string) ([]Message, error)
    DeleteMessage(chatID, messageID string) error
}