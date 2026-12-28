// Package bridge is the one door between the app and the core. The app sends a
// JSON request and gets a JSON reply; nothing else crosses.
package bridge

import (
	"encoding/json"
	"remy/core/db"
	"remy/core/llm"
	"runtime"
	"time"
)

const (
	Version         = "0.1.0"
	MaxRequestBytes = 1 << 20
)

type request struct {
	Method string          `json:"method"`
	Params json.RawMessage `json:"params"`
}

// Reply follows the project's error shape: a machine code and a plain sentence.
type Reply struct {
	OK      bool   `json:"ok"`
	Result  any    `json:"result,omitempty"`
	Error   string `json:"error,omitempty"`
	Message string `json:"message,omitempty"`
}

type Info struct {
	Version  string `json:"version"`
	Platform string `json:"platform"`
}

func fail(code, message string) Reply { return Reply{Error: code, Message: message} }

// Bridge holds the database connection and path
type Bridge struct {
	db_path string
	store   *db.Store
}

// defaultBridge is the package-level singleton used by all bridge methods.
// It ensures the database connection survives across separate FFI calls.
var defaultBridge = &Bridge{}

// NewBridge creates a new bridge instance (for tests).
func NewBridge() *Bridge {
	return &Bridge{}
}

// set_db_path sets the database path on the default bridge instance.
func set_db_path(path string) error {
	defaultBridge.db_path = path
	return nil
}

// getStore returns the database store instance from the default bridge.
func getStore() (*db.Store, error) {
	if defaultBridge.store == nil {
		store, err := db.NewStore(defaultBridge.db_path)
		if err != nil {
			return nil, err
		}
		defaultBridge.store = store
	}
	return defaultBridge.store, nil
}

var methods = map[string]func(json.RawMessage) Reply{
	"core.info": func(json.RawMessage) Reply {
		return Reply{OK: true, Result: Info{Version: Version, Platform: runtime.GOOS + "/" + runtime.GOARCH}}
	},
}

// Handle never panics and never returns a raw error to the app.
func Handle(raw []byte) (out []byte) {
	defer func() {
		if recover() != nil {
			out = encode(fail("internal", "Something went wrong inside Remy. Please try again."))
		}
	}()
	if len(raw) > MaxRequestBytes {
		return encode(fail("too_large", "That request was too big to handle."))
	}
	var req request
	if err := json.Unmarshal(raw, &req); err != nil {
		return encode(fail("bad_request", "The request could not be read."))
	}
	method, ok := methods[req.Method]
	if !ok {
		return encode(fail("unknown_method", "This version of Remy does not know how to do that."))
	}
	return encode(method(req.Params))
}

// Conversation represents a conversation in the database
type Conversation struct {
	ID         string    `json:"id"`
	Title      string    `json:"title"`
	UserID     string    `json:"user_id"`
	CreatedAt  time.Time `json:"created_at"`
	UpdatedAt  time.Time `json:"updated_at"`
	IsArchived bool      `json:"is_archived"`
	IsDeleted  bool      `json:"is_deleted"`
}

// save_conversation saves a conversation to the database
func save_conversation(raw json.RawMessage) Reply {
	var params struct {
		ConversationID string          `json:"conversation_id"`
		Title          string          `json:"title"`
		UserID         string          `json:"user_id"`
		Messages       []llm.Message   `json:"messages"`
	}
	if err := json.Unmarshal(raw, &params); err != nil {
		return fail("bad_request", "The request could not be read.")
	}
	
	store, err := getStore()
	if err != nil {
		return fail("internal", "Could not initialize database.")
	}
	
	conv := db.Conversation{
		ID:        params.ConversationID,
		Title:     params.Title,
		UserID:    params.UserID,
		CreatedAt: time.Now(),
		UpdatedAt: time.Now(),
		IsArchived: false,
		IsDeleted: false,
	}
	
	if err := store.SaveConversation(conv); err != nil {
		return fail("internal", "Could not save conversation.")
	}
	
	return Reply{OK: true, Result: Conversation{ID: conv.ID, Title: conv.Title}}
}

// load_conversation loads a conversation from the database
func load_conversation(raw json.RawMessage) Reply {
	var params struct {
		ConversationID string `json:"conversation_id"`
	}
	if err := json.Unmarshal(raw, &params); err != nil {
		return fail("bad_request", "The request could not be read.")
	}
	
	store, err := getStore()
	if err != nil {
		return fail("internal", "Could not initialize database.")
	}
	
	conv, err := store.LoadConversation(params.ConversationID)
	if err != nil {
		return fail("internal", "Could not load conversation.")
	}
	
	return Reply{OK: true, Result: conv}
}

// list_conversations lists conversations for a user
func list_conversations(raw json.RawMessage) Reply {
	var params struct {
		UserID string `json:"user_id"`
	}
	if err := json.Unmarshal(raw, &params); err != nil {
		return fail("bad_request", "The request could not be read.")
	}
	
	store, err := getStore()
	if err != nil {
		return fail("internal", "Could not initialize database.")
	}
	
	convs, err := store.ListConversations(params.UserID)
	if err != nil {
		return fail("internal", "Could not list conversations.")
	}
	
	return Reply{OK: true, Result: convs}
}

// rename_conversation renames a conversation
func rename_conversation(raw json.RawMessage) Reply {
	var params struct {
		ConversationID string `json:"conversation_id"`
		NewTitle       string `json:"new_title"`
	}
	if err := json.Unmarshal(raw, &params); err != nil {
		return fail("bad_request", "The request could not be read.")
	}
	
	store, err := getStore()
	if err != nil {
		return fail("internal", "Could not initialize database.")
	}
	
	if err := store.RenameConversation(params.ConversationID, params.NewTitle); err != nil {
		return fail("internal", "Could not rename conversation.")
	}
	
	return Reply{OK: true}
}

// archive_conversation archives a conversation
func archive_conversation(raw json.RawMessage) Reply {
	var params struct {
		ConversationID string `json:"conversation_id"`
	}
	if err := json.Unmarshal(raw, &params); err != nil {
		return fail("bad_request", "The request could not be read.")
	}
	
	store, err := getStore()
	if err != nil {
		return fail("internal", "Could not initialize database.")
	}
	
	if err := store.ArchiveConversation(params.ConversationID); err != nil {
		return fail("internal", "Could not archive conversation.")
	}
	
	return Reply{OK: true}
}

// delete_conversation deletes a conversation
func delete_conversation(raw json.RawMessage) Reply {
	var params struct {
		ConversationID string `json:"conversation_id"`
	}
	if err := json.Unmarshal(raw, &params); err != nil {
		return fail("bad_request", "The request could not be read.")
	}
	
	store, err := getStore()
	if err != nil {
		return fail("internal", "Could not initialize database.")
	}
	
	if err := store.DeleteConversation(params.ConversationID); err != nil {
		return fail("internal", "Could not delete conversation.")
	}
	
	return Reply{OK: true}
}

// set_db_path sets the database path
func set_db_path(raw json.RawMessage) Reply {
	var params struct {
		Path string `json:"path"`
	}
	if err := json.Unmarshal(raw, &params); err != nil {
		return fail("bad_request", "The request could not be read.")
	}
	
	if err := set_db_path(params.Path); err != nil {
		return fail("internal", "Could not set database path.")
	}
	
	return Reply{OK: true}
}

// save_message saves a single message to a conversation
func save_message(raw json.RawMessage) Reply {
	var params struct {
		ConversationID string `json:"conversation_id"`
		Role           string `json:"role"`
		Content        string `json:"content"`
		ToolCallID     string `json:"tool_call_id,omitempty"`
		ToolResult     string `json:"tool_result,omitempty"`
	}
	if err := json.Unmarshal(raw, &params); err != nil {
		return fail("bad_request", "The request could not be read.")
	}

	store, err := getStore()
	if err != nil {
		return fail("internal", "Could not initialize database.")
	}

	msg := db.Message{
		ID:            "msg-" + params.ConversationID + "-" + params.Role,
		ConversationID: params.ConversationID,
		Role:          params.Role,
		Content:       params.Content,
		ToolCallID:    params.ToolCallID,
		ToolResult:    params.ToolResult,
		CreatedAt:     time.Now(),
	}

	if err := store.SaveMessage(params.ConversationID, msg); err != nil {
		return fail("internal", "Could not save message.")
	}

	return Reply{OK: true, Result: msg}
}

// load_messages loads all messages for a conversation
func load_messages(raw json.RawMessage) Reply {
	var params struct {
		ConversationID string `json:"conversation_id"`
	}
	if err := json.Unmarshal(raw, &params); err != nil {
		return fail("bad_request", "The request could not be read.")
	}

	store, err := getStore()
	if err != nil {
		return fail("internal", "Could not initialize database.")
	}

	msgs, err := store.LoadMessages(params.ConversationID)
	if err != nil {
		return fail("internal", "Could not load messages.")
	}

	return Reply{OK: true, Result: msgs}
}

// Add new methods to the methods map
func init() {
	methods["save_conversation"] = save_conversation
	methods["load_conversation"] = load_conversation
	methods["list_conversations"] = list_conversations
	methods["rename_conversation"] = rename_conversation
	methods["archive_conversation"] = archive_conversation
	methods["delete_conversation"] = delete_conversation
	methods["set_db_path"] = set_db_path
	methods["save_message"] = save_message
	methods["load_messages"] = load_messages
}

func encode(r Reply) []byte {
	b, err := json.Marshal(r)
	if err != nil {
		return []byte(`{"ok":false,"error":"internal","message":"Something went wrong inside Remy. Please try again."}`)
	}
	return b
}
