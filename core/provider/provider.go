// Package provider holds what every cloud model connection shares: the plain
// errors a person may see, the address rules, and a client that never lets a
// key leave for another host.
package provider

import (
	"bufio"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/url"
	"strings"
	"time"
)

// A provider's own error text is never passed on, because it can repeat a key
// or a prompt. These are the only errors a connection returns.
var (
	ErrConfig      = errors.New("provider: the connection settings are not usable")
	ErrAuth        = errors.New("provider: the key was not accepted")
	ErrRateLimited = errors.New("provider: the provider asked us to slow down")
	ErrUnavailable = errors.New("provider: the provider could not be reached")
	ErrRejected    = errors.New("provider: the provider did not accept the request")
	ErrBadReply    = errors.New("provider: the provider's reply could not be read")
	ErrRefused     = errors.New("provider: the model declined to answer")
)

const (
	MaxLineBytes  = 1 << 20
	MaxReplyBytes = 8 << 20
)

// BaseURL checks an address and returns it without a trailing slash. Plain
// http is only allowed for a server on this device.
func BaseURL(raw string) (string, error) {
	u, err := url.Parse(strings.TrimRight(raw, "/"))
	if err != nil || u.Host == "" || u.User != nil || u.RawQuery != "" || u.Fragment != "" {
		return "", fmt.Errorf("%w: address", ErrConfig)
	}
	if u.Scheme != "https" && !(u.Scheme == "http" && isLoopback(u.Hostname())) {
		return "", fmt.Errorf("%w: the address must use https", ErrConfig)
	}
	return u.String(), nil
}

func isLoopback(host string) bool {
	if host == "localhost" {
		return true
	}
	ip := net.ParseIP(host)
	return ip != nil && ip.IsLoopback()
}

// Name checks a connection name. A slash would break "provider/model" references.
func Name(name string) error {
	if name == "" || strings.Contains(name, "/") {
		return fmt.Errorf("%w: name", ErrConfig)
	}
	return nil
}

// Headers refuses extra headers that could replace the ones carrying the key.
func Headers(extra map[string]string, reserved ...string) error {
	reserved = append(reserved, "Host")
	for k := range extra {
		for _, r := range reserved {
			if strings.EqualFold(k, r) {
				return fmt.Errorf("%w: header %s", ErrConfig, k)
			}
		}
	}
	return nil
}

// Client returns a copy of base (or a default client) that refuses redirects,
// since a redirect could carry the key to another host.
func Client(base *http.Client) *http.Client {
	var c http.Client
	if base != nil {
		c = *base
	} else {
		tr := http.DefaultTransport.(*http.Transport).Clone()
		tr.ResponseHeaderTimeout = 90 * time.Second
		c.Transport = tr
	}
	c.CheckRedirect = func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }
	return &c
}

func StatusError(code int) error {
	switch {
	case code == http.StatusOK:
		return nil
	case code == http.StatusUnauthorized || code == http.StatusForbidden:
		return ErrAuth
	case code == http.StatusTooManyRequests:
		return ErrRateLimited
	case code >= 500 || (code >= 300 && code < 400):
		return ErrUnavailable
	default:
		return ErrRejected
	}
}

// Events reads a server-sent event stream and calls fn with each data line.
// fn returns true when the stream is finished.
func Events(r io.Reader, fn func(data string) (done bool, err error)) error {
	sc := bufio.NewScanner(io.LimitReader(r, MaxReplyBytes))
	sc.Buffer(make([]byte, 0, 64<<10), MaxLineBytes)
	for sc.Scan() {
		data, ok := strings.CutPrefix(sc.Text(), "data:")
		if !ok {
			continue
		}
		done, err := fn(strings.TrimSpace(data))
		if err != nil {
			return err
		}
		if done {
			return nil
		}
	}
	return ErrBadReply
}

// Our tool names use dots ("github.list_prs"). Provider formats do not allow
// dots, and our names never contain a dash, so the swap is exact both ways.
func WireToolName(name string) string  { return strings.ReplaceAll(name, ".", "-") }
func LocalToolName(name string) string { return strings.ReplaceAll(name, "-", ".") }

// ObjectOrEmpty returns raw when it is a JSON object, and {} otherwise.
// Providers require tool arguments to be an object when a call is replayed.
func ObjectOrEmpty(raw json.RawMessage) json.RawMessage {
	var obj map[string]json.RawMessage
	if json.Unmarshal(raw, &obj) != nil || obj == nil {
		return json.RawMessage(`{}`)
	}
	return raw
}

// Arguments turns what a model streamed as tool arguments into something that
// can always be stored. Broken JSON is kept as text, which the runner refuses.
func Arguments(streamed string) json.RawMessage {
	streamed = strings.TrimSpace(streamed)
	if streamed == "" {
		return json.RawMessage(`{}`)
	}
	if !json.Valid([]byte(streamed)) {
		quoted, _ := json.Marshal(streamed)
		return quoted
	}
	return json.RawMessage(streamed)
}
