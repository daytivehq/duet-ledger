package app

import (
	"bytes"
	"image"
	"image/color"
	"image/jpeg"
)

// Average source pixels before JPEG encoding. Keep the full-size upload and
// its digest unchanged for attachments and duplicate checks.
func analysisImage(src *image.RGBA, limit int) ([]byte, error) {
	w, h := src.Bounds().Dx(), src.Bounds().Dy()
	if max(w, h) <= limit {
		return nil, nil
	}
	dw, dh := max(1, w*limit/max(w, h)), max(1, h*limit/max(w, h))
	dst := image.NewRGBA(image.Rect(0, 0, dw, dh))
	for y := 0; y < dh; y++ {
		top, bottom := y*h/dh, (y+1)*h/dh
		for x := 0; x < dw; x++ {
			left, right := x*w/dw, (x+1)*w/dw
			var r, g, b int
			for j := top; j < bottom; j++ {
				row := src.Pix[j*src.Stride+4*left : j*src.Stride+4*right]
				for len(row) >= 4 {
					r += int(row[0])
					g += int(row[1])
					b += int(row[2])
					row = row[4:]
				}
			}
			n := (bottom - top) * (right - left)
			dst.SetRGBA(x, y, color.RGBA{uint8(r / n), uint8(g / n), uint8(b / n), 255})
		}
	}
	var buf bytes.Buffer
	err := jpeg.Encode(&buf, dst, &jpeg.Options{Quality: 90})
	return buf.Bytes(), err
}
