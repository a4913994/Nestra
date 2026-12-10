package plist

import (
	"bytes"
	"testing"
)

func TestRoundTripXMLPlist(t *testing.T) {
	in := map[string]any{
		"MessageType": "ListDevices",
		"DeviceID":    42,
		"Trusted":     true,
		"Ratio":       0.95,
		"Raw":         []byte("hello-ios"),
		"Nested": map[string]any{
			"Items": []any{"a", "b"},
		},
	}

	encoded, err := MarshalXML(in)
	if err != nil {
		t.Fatalf("MarshalXML: %v", err)
	}

	decoded, err := UnmarshalXML(encoded)
	if err != nil {
		t.Fatalf("UnmarshalXML: %v", err)
	}
	dict, ok := AsDict(decoded)
	if !ok {
		t.Fatalf("expected dict, got %T", decoded)
	}
	if GetString(dict, "MessageType") != "ListDevices" {
		t.Fatalf("unexpected MessageType: %v", dict["MessageType"])
	}
	if n, ok := GetInt64(dict, "DeviceID"); !ok || n != 42 {
		t.Fatalf("unexpected DeviceID: %v", dict["DeviceID"])
	}
	if b, ok := GetBool(dict, "Trusted"); !ok || !b {
		t.Fatalf("unexpected Trusted: %v", dict["Trusted"])
	}
	if raw, ok := GetBytes(dict, "Raw"); !ok || !bytes.Equal(raw, []byte("hello-ios")) {
		t.Fatalf("unexpected Raw: %v", dict["Raw"])
	}
}
