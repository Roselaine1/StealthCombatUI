"""Reads rows of chosen tables from a MySQL dump (INSERT INTO `t` VALUES (...),(...);)."""
import re
def parse_values(s, i):
    rows, n = [], len(s)
    while i < n:
        while i < n and s[i] in ' ,\n\r\t': i += 1
        if i >= n or s[i] == ';': return rows, i + 1
        assert s[i] == '(', s[i:i+50]
        i += 1; row = []
        while True:
            while s[i] == ' ': i += 1
            if s[i] == "'":
                i += 1; buf = []
                while True:
                    c = s[i]
                    if c == '\\': buf.append({'n':'\n','t':'\t','r':'\r','0':'\0'}.get(s[i+1], s[i+1])); i += 2; continue
                    if c == "'":
                        if s[i+1] == "'": buf.append("'"); i += 2; continue
                        i += 1; break
                    buf.append(c); i += 1
                row.append(''.join(buf))
            else:
                j = i
                while s[j] not in ',)': j += 1
                tok = s[i:j].strip(); i = j
                row.append(None if tok == 'NULL' else (float(tok) if ('.' in tok or 'e' in tok.lower()) and not tok.startswith('0x') else int(tok, 16) if tok.startswith('0x') else int(tok)))
            while s[i] == ' ': i += 1
            if s[i] == ',': i += 1; continue
            if s[i] == ')': i += 1; break
        rows.append(row)
    return rows, i
def load(sql, tables):
    out = {t: [] for t in tables}
    cols = {}
    for t in tables:
        m = re.search(r'CREATE TABLE `%s` \((.*?)\n\)' % t, sql, re.S)
        cols[t] = re.findall(r'^\s*`(\w+)`', m.group(1), re.M)
    for m in re.finditer(r'INSERT INTO `(\w+)` VALUES ', sql):
        t = m.group(1)
        if t in out:
            rows, _ = parse_values(sql, m.end())
            out[t].extend(rows)
    return out, cols
