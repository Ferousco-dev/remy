// Command libremy is the core built as a library the app loads. This file is
// the only place the core touches C memory.
package main

/*
#include <stdlib.h>
*/
import "C"

import (
	"unsafe"

	"remy/core/bridge"
)

// remy_alloc gives the app a buffer to write a request into. Free it with remy_free.
//
//export remy_alloc
func remy_alloc(n C.size_t) *C.char {
	return (*C.char)(C.calloc(n+1, 1))
}

// remy_call takes a NUL-terminated JSON request and returns a NUL-terminated
// JSON reply that the caller must pass to remy_free.
//
//export remy_call
func remy_call(req *C.char) *C.char {
	var raw []byte
	if req != nil {
		raw = []byte(C.GoString(req))
	}
	return C.CString(string(bridge.Handle(raw)))
}

//export remy_free
func remy_free(p *C.char) {
	C.free(unsafe.Pointer(p))
}

func main() {}
