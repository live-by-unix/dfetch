#!/bin/bash

if [[ "$OSTYPE" == "msys" || "$OSTYPE" == "cygwin" || "$OSTYPE" == "win32" ]]; then
    [ -f "/c/bin/dfetch.exe" ] && rm "/c/bin/dfetch.exe"
else
    [ -f "/usr/local/bin/dfetch" ] && sudo rm "/usr/local/bin/dfetch"
fi

cat << 'EOF' > main.go
package main
import (
	"crypto/tls"
	"fmt"
	"io"
	"net/http"
	"os"
	"os/exec"
	"path"
	"strconv"
	"strings"
	"sync"
	"time"
)
func main() {
	if len(os.Args) < 2 {
		fmt.Println("DFetch 3.0\nUsage: dfetch --<threads> <url>")
		return
	}
	threads := 1
	targetURL := ""
	for _, arg := range os.Args[1:] {
		if strings.HasPrefix(arg, "--") {
			t, _ := strconv.Atoi(arg[2:])
			if t > 0 { threads = t }
		} else {
			targetURL = arg
		}
	}
	tr := &http.Transport{TLSClientConfig: &tls.Config{InsecureSkipVerify: true}}
	client := &http.Client{Transport: tr, Timeout: 30 * time.Second}
	req, _ := http.NewRequest("GET", targetURL, nil)
	req.Header.Set("User-Agent", "Mozilla/5.0")
	resp, err := client.Do(req)
	if err != nil { return }
	defer resp.Body.Close()
	finalURL := resp.Request.URL.String()
	filename := path.Base(resp.Request.URL.Path)
	if filename == "." || filename == "/" || filename == "" { filename = "dfetch_out" }
	size, _ := strconv.ParseInt(resp.Header.Get("Content-Length"), 10, 64)
	if resp.Header.Get("Accept-Ranges") != "bytes" || size <= 0 {
		cmd := exec.Command("wget", "-O", filename, targetURL)
		cmd.Stdout = os.Stdout
		cmd.Stderr = os.Stderr
		cmd.Run()
		return
	}
	f, _ := os.Create(filename)
	f.Truncate(size)
	f.Close()
	var wg sync.WaitGroup
	chunk := size / int64(threads)
	for i := 0; i < threads; i++ {
		wg.Add(1)
		go func(id int) {
			defer wg.Done()
			min := int64(id) * chunk
			max := min + chunk - 1
			if id == threads-1 { max = size - 1 }
			partName := fmt.Sprintf("%s.part%d", filename, id)
			rangeHeader := fmt.Sprintf("Range: bytes=%d-%d", min, max)
			cmd := exec.Command("wget", "--header", rangeHeader, "-O", partName, finalURL)
			cmd.Run()
			src, _ := os.Open(partName)
			dst, _ := os.OpenFile(filename, os.O_WRONLY, 0644)
			dst.Seek(min, 0)
			io.Copy(dst, src)
			src.Close()
			dst.Close()
			os.Remove(partName)
			fmt.Printf("Straw %d combined\n", id)
		}(i)
	}
	wg.Wait()
	fmt.Println("DFetch 3.0 Complete.")
}
EOF

go build -o dfetch main.go

if [[ "$OSTYPE" == "msys" || "$OSTYPE" == "cygwin" || "$OSTYPE" == "win32" ]]; then
    mkdir -p /c/bin
    mv dfetch dfetch.exe
    cp dfetch.exe /c/bin/
else
    chmod +x dfetch
    sudo mv dfetch /usr/local/bin/dfetch
fi

rm main.go
