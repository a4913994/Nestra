package plist

import (
	"bytes"
	"encoding/base64"
	"encoding/xml"
	"fmt"
	"io"
	"sort"
	"strconv"
	"strings"
	"time"
)

const xmlHeader = `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
`

// MarshalXML encodes a Go value (map[string]any, []any, string, int/int64/uint64, float64, bool, []byte, time.Time)
// into Apple XML Property List 1.0 format.
func MarshalXML(v any) ([]byte, error) {
	var buf bytes.Buffer
	buf.WriteString(xmlHeader)
	if err := writeValue(&buf, v, 0); err != nil {
		return nil, err
	}
	buf.WriteString("</plist>\n")
	return buf.Bytes(), nil
}

func writeIndent(buf *bytes.Buffer, depth int) {
	for i := 0; i < depth; i++ {
		buf.WriteByte('\t')
	}
}

func writeValue(buf *bytes.Buffer, v any, depth int) error {
	switch x := v.(type) {
	case map[string]any:
		writeIndent(buf, depth)
		buf.WriteString("<dict>\n")
		keys := make([]string, 0, len(x))
		for k := range x {
			keys = append(keys, k)
		}
		sort.Strings(keys)
		for _, k := range keys {
			writeIndent(buf, depth+1)
			buf.WriteString("<key>")
			_ = xml.EscapeText(buf, []byte(k))
			buf.WriteString("</key>\n")
			if err := writeValue(buf, x[k], depth+1); err != nil {
				return err
			}
		}
		writeIndent(buf, depth)
		buf.WriteString("</dict>\n")
	case []any:
		writeIndent(buf, depth)
		buf.WriteString("<array>\n")
		for _, item := range x {
			if err := writeValue(buf, item, depth+1); err != nil {
				return err
			}
		}
		writeIndent(buf, depth)
		buf.WriteString("</array>\n")
	case []string:
		writeIndent(buf, depth)
		buf.WriteString("<array>\n")
		for _, item := range x {
			if err := writeValue(buf, item, depth+1); err != nil {
				return err
			}
		}
		writeIndent(buf, depth)
		buf.WriteString("</array>\n")
	case string:
		writeIndent(buf, depth)
		buf.WriteString("<string>")
		_ = xml.EscapeText(buf, []byte(x))
		buf.WriteString("</string>\n")
	case int:
		writeIndent(buf, depth)
		fmt.Fprintf(buf, "<integer>%d</integer>\n", x)
	case int32:
		writeIndent(buf, depth)
		fmt.Fprintf(buf, "<integer>%d</integer>\n", x)
	case int64:
		writeIndent(buf, depth)
		fmt.Fprintf(buf, "<integer>%d</integer>\n", x)
	case uint16:
		writeIndent(buf, depth)
		fmt.Fprintf(buf, "<integer>%d</integer>\n", x)
	case uint32:
		writeIndent(buf, depth)
		fmt.Fprintf(buf, "<integer>%d</integer>\n", x)
	case uint64:
		writeIndent(buf, depth)
		fmt.Fprintf(buf, "<integer>%d</integer>\n", x)
	case float64:
		writeIndent(buf, depth)
		fmt.Fprintf(buf, "<real>%g</real>\n", x)
	case bool:
		writeIndent(buf, depth)
		if x {
			buf.WriteString("<true/>\n")
		} else {
			buf.WriteString("<false/>\n")
		}
	case []byte:
		writeIndent(buf, depth)
		buf.WriteString("<data>")
		buf.WriteString(base64.StdEncoding.EncodeToString(x))
		buf.WriteString("</data>\n")
	case time.Time:
		writeIndent(buf, depth)
		buf.WriteString("<date>")
		buf.WriteString(x.UTC().Format(time.RFC3339))
		buf.WriteString("</date>\n")
	case nil:
		writeIndent(buf, depth)
		buf.WriteString("<string></string>\n")
	default:
		return fmt.Errorf("unsupported plist value type %T", v)
	}
	return nil
}

// UnmarshalXML decodes an Apple Property List (auto-detecting both XML and bplist00 binary format)
// into native Go values (map[string]any, []any, string, int64, float64, bool, []byte, time.Time).
func UnmarshalXML(data []byte) (any, error) {
	if bytes.HasPrefix(data, []byte("bplist00")) {
		return UnmarshalBinary(data)
	}
	dec := xml.NewDecoder(bytes.NewReader(data))
	for {
		tok, err := dec.Token()
		if err != nil {
			return nil, fmt.Errorf("plist decode: %w", err)
		}
		if se, ok := tok.(xml.StartElement); ok && se.Name.Local == "plist" {
			return decodeNextValue(dec)
		}
	}
}

func decodeNextValue(dec *xml.Decoder) (any, error) {
	for {
		tok, err := dec.Token()
		if err != nil {
			return nil, err
		}
		if se, ok := tok.(xml.StartElement); ok {
			return decodeElement(dec, se)
		}
		if _, ok := tok.(xml.EndElement); ok {
			return nil, io.EOF
		}
	}
}

func decodeElement(dec *xml.Decoder, se xml.StartElement) (any, error) {
	switch se.Name.Local {
	case "dict":
		result := make(map[string]any)
		for {
			tok, err := dec.Token()
			if err != nil {
				return nil, err
			}
			switch t := tok.(type) {
			case xml.EndElement:
				if t.Name.Local == "dict" {
					return result, nil
				}
			case xml.StartElement:
				if t.Name.Local != "key" {
					return nil, fmt.Errorf("expected <key> in <dict>, got <%s>", t.Name.Local)
				}
				var key string
				if err := dec.DecodeElement(&key, &t); err != nil {
					return nil, err
				}
				val, err := decodeNextValue(dec)
				if err != nil {
					return nil, err
				}
				result[key] = val
			}
		}
	case "array":
		result := make([]any, 0)
		for {
			tok, err := dec.Token()
			if err != nil {
				return nil, err
			}
			switch t := tok.(type) {
			case xml.EndElement:
				if t.Name.Local == "array" {
					return result, nil
				}
			case xml.StartElement:
				val, err := decodeElement(dec, t)
				if err != nil {
					return nil, err
				}
				result = append(result, val)
			}
		}
	case "string":
		var s string
		if err := dec.DecodeElement(&s, &se); err != nil {
			return nil, err
		}
		return s, nil
	case "integer":
		var s string
		if err := dec.DecodeElement(&s, &se); err != nil {
			return nil, err
		}
		s = strings.TrimSpace(s)
		if v, err := strconv.ParseInt(s, 10, 64); err == nil {
			return v, nil
		}
		if u, err := strconv.ParseUint(s, 10, 64); err == nil {
			return int64(u), nil
		}
		return int64(0), fmt.Errorf("invalid plist integer %q", s)
	case "real":
		var s string
		if err := dec.DecodeElement(&s, &se); err != nil {
			return nil, err
		}
		return strconv.ParseFloat(strings.TrimSpace(s), 64)
	case "true":
		if err := skipToEnd(dec, "true"); err != nil {
			return nil, err
		}
		return true, nil
	case "false":
		if err := skipToEnd(dec, "false"); err != nil {
			return nil, err
		}
		return false, nil
	case "data":
		var s string
		if err := dec.DecodeElement(&s, &se); err != nil {
			return nil, err
		}
		cleaned := strings.Map(func(r rune) rune {
			if r == ' ' || r == '\t' || r == '\n' || r == '\r' {
				return -1
			}
			return r
		}, s)
		return base64.StdEncoding.DecodeString(cleaned)
	case "date":
		var s string
		if err := dec.DecodeElement(&s, &se); err != nil {
			return nil, err
		}
		t, err := time.Parse(time.RFC3339, strings.TrimSpace(s))
		if err != nil {
			return strings.TrimSpace(s), nil
		}
		return t, nil
	default:
		if err := dec.Skip(); err != nil {
			return nil, err
		}
		return nil, nil
	}
}

func skipToEnd(dec *xml.Decoder, name string) error {
	for {
		tok, err := dec.Token()
		if err != nil {
			return err
		}
		if ee, ok := tok.(xml.EndElement); ok && ee.Name.Local == name {
			return nil
		}
	}
}

// Helpers for safely extracting typed fields from plist dictionaries.
func AsDict(v any) (map[string]any, bool) {
	m, ok := v.(map[string]any)
	return m, ok
}

func GetString(d map[string]any, key string) string {
	if v, ok := d[key].(string); ok {
		return v
	}
	return ""
}

func GetInt64(d map[string]any, key string) (int64, bool) {
	switch v := d[key].(type) {
	case int64:
		return v, true
	case int:
		return int64(v), true
	case float64:
		return int64(v), true
	default:
		return 0, false
	}
}

func GetBool(d map[string]any, key string) (bool, bool) {
	v, ok := d[key].(bool)
	return v, ok
}

func GetBytes(d map[string]any, key string) ([]byte, bool) {
	v, ok := d[key].([]byte)
	return v, ok
}
