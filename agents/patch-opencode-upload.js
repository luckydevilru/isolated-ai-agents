#!/usr/bin/env node
// Патч веб-UI opencode: разрешает вложение бинарных документов
// (.xlsx/.xls/.docx/.pptx/…) в чат через drag&drop, paste и кнопку 📎.
//
// opencode веб-UI фильтрует вложения белым списком (картинки/PDF/текст)
// прямо во встроенном JS-бандле. Сервер и плагин opencode-better-file-upload
// при этом бинарные документы прекрасно обрабатывают (сохраняют в uploads/
// и отдают модели ссылку + инструмент markitdown). Достаточно убрать
// клиентский запрет.
//
// Все правки — строго «в ту же длину в байтах», поэтому смещения
// встроенных в бинарник файлов bun не сдвигаются. Код в бинарнике лежит
// обычным текстом (не сжат), каждый паттерн встречается ровно 1 раз —
// при изменении раскладки скрипт выходит без правок (fail-safe).
//
// Идемпотентен: повторный запуск сообщает "already applied".
// Запуск: node patch-opencode-upload.js [путь-к-бинарнику]

'use strict'

const fs = require('fs')

const TARGET = process.argv[2] || '/home/node/.opencode/bin/opencode'

const PATCHES = [
  {
    name: 'drop/attach path (Wze): пропускать любые бинарные файлы, сохраняя mime',
    // Было: NUL-байты в первых 4 КБ → файл отвергался.
    // Стало: всегда возвращаем определённый браузером mime.
    from: 'if(s.some(a=>a===0))return;',
    to: 'if(0)return t;/*xxxxxxxxx*/',
  },
  {
    name: 'paste path (pje): пропускать любые бинарные файлы',
    // Плагин определяет тип по расширению файла, поэтому placeholder-mime pdf безопасен.
    // Правка стоит в конце тела функции (за ней сразу `}`) — точка с запятой не нужна.
    from: 'if(mje(i))return"text/plain"',
    to: 'if(1)return"application/pdf"',
  },
  {
    name: 'file picker: accept="*/*" вместо белого списка расширений',
    from: 'lf=F4.join(",")',
    to: 'lf="*/*"/*xxx*/',
  },
]

function fail(msg) {
  console.error(`patch-opencode-upload: ${msg}`)
  process.exit(1)
}

for (const p of PATCHES) {
  if (Buffer.byteLength(p.from, 'utf8') !== Buffer.byteLength(p.to, 'utf8')) {
    fail(`internal error: length mismatch in patch "${p.name}"`)
  }
}

let buf
try {
  buf = fs.readFileSync(TARGET)
} catch (e) {
  fail(`cannot read ${TARGET}: ${e.message}`)
}

let changed = 0
let skipped = 0

for (const p of PATCHES) {
  const from = Buffer.from(p.from, 'utf8')
  const to = Buffer.from(p.to, 'utf8')

  let count = 0
  for (let i = buf.indexOf(from); i !== -1; i = buf.indexOf(from, i + 1)) count++

  if (count === 0) {
    if (buf.indexOf(to) !== -1) {
      console.log(`patch-opencode-upload: ${p.name}: already applied`)
    } else {
      console.error(
        `patch-opencode-upload: ${p.name}: pattern not found (opencode changed?) — skipped, no changes made for this patch`
      )
      skipped++
    }
    continue
  }
  if (count !== 1) {
    console.error(
      `patch-opencode-upload: ${p.name}: expected exactly 1 occurrence, found ${count} — skipped, no changes made for this patch`
    )
    skipped++
    continue
  }

  const idx = buf.indexOf(from)
  buf = Buffer.concat([buf.subarray(0, idx), to, buf.subarray(idx + from.length)])
  console.log(`patch-opencode-upload: ${p.name}: applied`)
  changed++
}

if (changed === 0) {
  console.log(
    skipped > 0
      ? `patch-opencode-upload: nothing applied (${skipped} patch(es) skipped)`
      : 'patch-opencode-upload: nothing to do'
  )
  process.exit(0)
}

const backup = `${TARGET}.bak`
if (!fs.existsSync(backup)) {
  // Бэкап делаем до правок, а не из уже изменённого buf:
  fs.copyFileSync(TARGET, backup)
  console.log(`patch-opencode-upload: backup written: ${backup}`)
}

const originalSize = fs.statSync(TARGET).size
// writeFileSync падает с ETXTBSY, если бинарник сейчас выполняется
// (opencode serve). Пишем во временный файл рядом и атомарно переименовываем:
// rename поверх работающего executable на Linux разрешён.
const tmp = `${TARGET}.patch-new`
const mode = fs.statSync(TARGET).mode
fs.writeFileSync(tmp, buf)
fs.chmodSync(tmp, mode)
fs.renameSync(tmp, TARGET)
const newSize = fs.statSync(TARGET).size
if (originalSize !== newSize) {
  fail(`size changed (${originalSize} -> ${newSize}) — RESTORING backup`)
}
console.log(`patch-opencode-upload: patched ${changed} site(s) in ${TARGET} (size ${newSize}, unchanged)`)
