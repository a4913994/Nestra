package plist

import (
	"bytes"
	"encoding/binary"
	"fmt"
	"math"
	"time"
	"unicode/utf16"
)

var appleEpoch = time.Date(2001, 1, 1, 0, 0, 0, 0, time.UTC)

// UnmarshalBinary decodes an Apple Binary Property List (bplist00) into native Go values
// (map[string]any, []any, string, int64, float64, bool, []byte, time.Time).
func UnmarshalBinary(data []byte) (any, error) {
	if len(data) < 40 || !bytes.HasPrefix(data, []byte("bplist00")) {
		return nil, fmt.Errorf("not a valid bplist00 payload")
	}

	trailer := data[len(data)-32:]
	offsetIntSize := int(trailer[6])
	objectRefSize := int(trailer[7])
	numObjects := binary.BigEndian.Uint64(trailer[8:16])
	topObject := binary.BigEndian.Uint64(trailer[16:24])
	offsetTableOffset := binary.BigEndian.Uint64(trailer[24:32])

	if offsetIntSize == 0 || offsetIntSize > 8 || objectRefSize == 0 || objectRefSize > 8 {
		return nil, fmt.Errorf("invalid bplist00 trailer sizes: off=%d ref=%d", offsetIntSize, objectRefSize)
	}
	tableEnd := offsetTableOffset + numObjects*uint64(offsetIntSize)
	if offsetTableOffset >= uint64(len(data)) || tableEnd > uint64(len(data)-32) {
		return nil, fmt.Errorf("bplist00 offset table out of bounds")
	}
	if topObject >= numObjects {
		return nil, fmt.Errorf("bplist00 top object index out of bounds")
	}

	offsets := make([]uint64, numObjects)
	for i := uint64(0); i < numObjects; i++ {
		pos := int(offsetTableOffset + i*uint64(offsetIntSize))
		offsets[i] = readBigEndianUint(data[pos : pos+offsetIntSize])
	}

	dec := &bplistDecoder{
		data:          data,
		offsets:       offsets,
		objectRefSize: objectRefSize,
		visiting:      make(map[uint64]bool),
	}
	return dec.decodeObject(topObject)
}

type bplistDecoder struct {
	data          []byte
	offsets       []uint64
	objectRefSize int
	visiting      map[uint64]bool
}

func (d *bplistDecoder) decodeObject(idx uint64) (any, error) {
	if idx >= uint64(len(d.offsets)) {
		return nil, fmt.Errorf("bplist00 object index %d out of range", idx)
	}
	if d.visiting[idx] {
		return nil, fmt.Errorf("bplist00 cycle detected at object %d", idx)
	}
	d.visiting[idx] = true
	defer delete(d.visiting, idx)

	off := int(d.offsets[idx])
	if off < 8 || off >= len(d.data)-32 {
		return nil, fmt.Errorf("bplist00 object %d offset %d out of bounds", idx, off)
	}

	marker := d.data[off]
	objType := marker & 0xF0
	objInfo := marker & 0x0F

	switch objType {
	case 0x00:
		switch objInfo {
		case 0x00:
			return nil, nil
		case 0x08:
			return false, nil
		case 0x09:
			return true, nil
		default:
			return nil, nil
		}

	case 0x10: // Integer
		nbytes := 1 << objInfo
		if off+1+nbytes > len(d.data) {
			return nil, fmt.Errorf("bplist00 integer truncated")
		}
		b := d.data[off+1 : off+1+nbytes]
		if nbytes == 16 {
			// Signed 128-bit integer (rare); take low 64 bits
			return int64(binary.BigEndian.Uint64(b[8:16])), nil
		}
		v := readBigEndianUint(b)
		if nbytes == 8 {
			return int64(v), nil
		}
		return int64(v), nil

	case 0x20: // Real (float32 / float64)
		nbytes := 1 << objInfo
		if off+1+nbytes > len(d.data) {
			return nil, fmt.Errorf("bplist00 real truncated")
		}
		b := d.data[off+1 : off+1+nbytes]
		if nbytes == 4 {
			return float64(math.Float32frombits(binary.BigEndian.Uint32(b))), nil
		}
		if nbytes == 8 {
			return math.Float64frombits(binary.BigEndian.Uint64(b)), nil
		}
		return nil, fmt.Errorf("unsupported bplist00 real width: %d", nbytes)

	case 0x30: // Date (float64 seconds since 2001-01-01)
		if off+9 > len(d.data) {
			return nil, fmt.Errorf("bplist00 date truncated")
		}
		secs := math.Float64frombits(binary.BigEndian.Uint64(d.data[off+1 : off+9]))
		return appleEpoch.Add(time.Duration(secs * float64(time.Second))), nil

	case 0x40: // Data ([]byte)
		length, start, err := d.readLength(off, objInfo)
		if err != nil || start+length > len(d.data) {
			return nil, fmt.Errorf("bplist00 data truncated")
		}
		out := make([]byte, length)
		copy(out, d.data[start:start+length])
		return out, nil

	case 0x50: // ASCII string
		length, start, err := d.readLength(off, objInfo)
		if err != nil || start+length > len(d.data) {
			return nil, fmt.Errorf("bplist00 ascii string truncated")
		}
		return string(d.data[start : start+length]), nil

	case 0x60: // UTF-16BE string (used for Chinese app names like 微信 / 蚂蚁钉 / 抖音!)
		charCount, start, err := d.readLength(off, objInfo)
		byteLen := charCount * 2
		if err != nil || start+byteLen > len(d.data) {
			return nil, fmt.Errorf("bplist00 utf16 string truncated")
		}
		u16 := make([]uint16, charCount)
		for i := 0; i < charCount; i++ {
			u16[i] = binary.BigEndian.Uint16(d.data[start+i*2 : start+i*2+2])
		}
		return string(utf16.Decode(u16)), nil

	case 0x80: // UID
		nbytes := int(objInfo) + 1
		if off+1+nbytes > len(d.data) {
			return nil, fmt.Errorf("bplist00 uid truncated")
		}
		return int64(readBigEndianUint(d.data[off+1 : off+1+nbytes])), nil

	case 0xA0, 0xC0: // Array / Set
		count, start, err := d.readLength(off, objInfo)
		if err != nil || start+count*d.objectRefSize > len(d.data) {
			return nil, fmt.Errorf("bplist00 array truncated")
		}
		arr := make([]any, 0, count)
		for i := 0; i < count; i++ {
			refPos := start + i*d.objectRefSize
			refIdx := readBigEndianUint(d.data[refPos : refPos+d.objectRefSize])
			val, err := d.decodeObject(refIdx)
			if err != nil {
				return nil, err
			}
			arr = append(arr, val)
		}
		return arr, nil

	case 0xD0: // Dictionary
		count, start, err := d.readLength(off, objInfo)
		if err != nil || start+count*2*d.objectRefSize > len(d.data) {
			return nil, fmt.Errorf("bplist00 dict truncated")
		}
		dict := make(map[string]any, count)
		valBase := start + count*d.objectRefSize
		for i := 0; i < count; i++ {
			kPos := start + i*d.objectRefSize
			vPos := valBase + i*d.objectRefSize
			kIdx := readBigEndianUint(d.data[kPos : kPos+d.objectRefSize])
			vIdx := readBigEndianUint(d.data[vPos : vPos+d.objectRefSize])
			kVal, err := d.decodeObject(kIdx)
			if err != nil {
				return nil, err
			}
			vVal, err := d.decodeObject(vIdx)
			if err != nil {
				return nil, err
			}
			keyStr, ok := kVal.(string)
			if !ok {
				keyStr = fmt.Sprintf("%v", kVal)
			}
			dict[keyStr] = vVal
		}
		return dict, nil

	default:
		return nil, fmt.Errorf("unsupported bplist00 object marker 0x%02x", marker)
	}
}

func (d *bplistDecoder) readLength(off int, objInfo byte) (int, int, error) {
	if objInfo != 0x0F {
		return int(objInfo), off + 1, nil
	}
	if off+2 > len(d.data) {
		return 0, 0, fmt.Errorf("bplist00 extended length truncated")
	}
	intMarker := d.data[off+1]
	if intMarker&0xF0 != 0x10 {
		return 0, 0, fmt.Errorf("bplist00 expected integer length marker, got 0x%02x", intMarker)
	}
	nbytes := 1 << (intMarker & 0x0F)
	if off+2+nbytes > len(d.data) {
		return 0, 0, fmt.Errorf("bplist00 extended integer length truncated")
	}
	val := readBigEndianUint(d.data[off+2 : off+2+nbytes])
	return int(val), off + 2 + nbytes, nil
}

func readBigEndianUint(b []byte) uint64 {
	var v uint64
	for _, x := range b {
		v = (v << 8) | uint64(x)
	}
	return v
}
