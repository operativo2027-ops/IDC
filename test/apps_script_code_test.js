const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const HEADERS = [
  'Nombre', 'apellidoPaterno', 'Apellido Materno', 'CURP', 'Clave de elector',
  'Numero Telefónico', 'calle', 'numero de domicilio', 'Colonia', 'CP',
  'Sección', 'Municipio', 'Referente', 'ID de ficha',
];
const DEDUPE_HEADERS = ['dedupe_key', 'record_id', 'request_id', 'received_at'];

class FakeRange {
  constructor(sheet, row, column, numRows = 1, numColumns = 1) {
    Object.assign(this, { sheet, row, column, numRows, numColumns });
  }

  setValues(values) {
    if (this.sheet.failWrites > 0) {
      this.sheet.failWrites--;
      throw new Error('Fallo de escritura simulado');
    }
    for (let r = 0; r < this.numRows; r++) {
      const targetRow = this.row + r - 1;
      while (this.sheet.rows.length <= targetRow) this.sheet.rows.push([]);
      const row = this.sheet.rows[targetRow];
      for (let c = 0; c < this.numColumns; c++) {
        row[this.column + c - 1] = values[r][c];
      }
    }
    return this;
  }

  getValues() {
    const result = [];
    for (let r = 0; r < this.numRows; r++) {
      const source = this.sheet.rows[this.row + r - 1] || [];
      const row = [];
      for (let c = 0; c < this.numColumns; c++) {
        row.push(source[this.column + c - 1] ?? '');
      }
      result.push(row);
    }
    return result;
  }

  setValue(value) {
    return this.setValues([[value]]);
  }
}

class FakeSheet {
  constructor(name, rows = []) {
    this.name = name;
    this.rows = rows.map((row) => [...row]);
    this.failWrites = 0;
  }

  getLastRow() { return this.rows.length; }
  getLastColumn() {
    return Math.max(0, ...this.rows.map((row) => row.length));
  }
  getRange(row, column, numRows, numColumns) {
    return new FakeRange(this, row, column, numRows, numColumns);
  }
}

class FakeSpreadsheet {
  constructor(mainRows = [HEADERS]) {
    this.main = new FakeSheet('Hoja 1', mainRows);
    this.dedupe = new FakeSheet('IDC_DEDUPE', [DEDUPE_HEADERS]);
  }

  getSheetByName(name) {
    if (name === 'Hoja 1') return this.main;
    if (name === 'IDC_DEDUPE') return this.dedupe;
    return null;
  }
  insertSheet(name) {
    if (name !== 'IDC_DEDUPE') throw new Error('Hoja inesperada');
    return this.dedupe;
  }
  getSheets() { return [this.main, this.dedupe]; }
}

function createRuntime(spreadsheet = new FakeSpreadsheet()) {
  const properties = new Map();
  const context = {
    console,
    SpreadsheetApp: { openById: () => spreadsheet },
    LockService: {
      getScriptLock: () => ({ waitLock() {}, releaseLock() {} }),
    },
    PropertiesService: {
      getScriptProperties: () => ({
        getProperty: (key) => properties.get(key) || null,
        setProperty: (key, value) => properties.set(key, value),
      }),
    },
    ContentService: {
      MimeType: { JSON: 'json' },
      createTextOutput: (content) => ({
        content,
        setMimeType() { return this; },
      }),
    },
  };
  vm.createContext(context);
  const source = fs.readFileSync(
    path.join(__dirname, '..', 'apps_script', 'Code.gs'),
    'utf8',
  );
  vm.runInContext(source, context, { filename: 'Code.gs' });
  return { context, spreadsheet };
}

function payload(overrides = {}) {
  return {
    action: 'upsert_records',
    request_id: 'request-1',
    jornada_id: 'J-1',
    records: [{
      id: 'IDC-1',
      jornada_id: 'J-1',
      dedupe_key: 'dedupe-1',
      filename: 'IDC-1.json',
      nombre: 'JUAN',
      paterno: 'PEREZ',
      materno: 'LOPEZ',
      curp: 'CURP1',
      ...overrides,
    }],
  };
}

function post(context, body) {
  const output = context.doPost({
    postData: { contents: JSON.stringify(body) },
  });
  return JSON.parse(output.content);
}

test('el receptor deduplica un request_id repetido', () => {
  const { context, spreadsheet } = createRuntime();
  const body = payload();
  assert.equal(post(context, body).ok, true);
  const retry = post(context, body);
  assert.equal(retry.duplicate_request, true);
  assert.equal(spreadsheet.main.rows.length, 2);
});

test('un reintento repara dedupe sin duplicar una fila principal ya escrita', () => {
  const { context, spreadsheet } = createRuntime();
  spreadsheet.dedupe.failWrites = 1;
  const body = payload();

  assert.equal(post(context, body).ok, false);
  assert.equal(spreadsheet.main.rows.length, 2);
  const retry = post(context, body);

  assert.equal(retry.ok, true);
  assert.equal(spreadsheet.main.rows.length, 2, 'No debe repetir la fila principal');
  assert.equal(spreadsheet.dedupe.rows.length, 2, 'Debe reparar la marca dedupe');
});

test('escribe cada valor bajo su encabezado aunque cambie el orden', () => {
  const reordered = [
    'Apellido Materno', 'Nombre', 'apellidoPaterno', 'ID de ficha',
  ];
  const spreadsheet = new FakeSpreadsheet([reordered]);
  const { context } = createRuntime(spreadsheet);

  assert.equal(post(context, payload()).ok, true);
  const headers = spreadsheet.main.rows[0];
  const row = spreadsheet.main.rows[1];
  const byHeader = Object.fromEntries(headers.map((header, i) => [header, row[i]]));
  assert.equal(byHeader.Nombre, 'JUAN');
  assert.equal(byHeader.apellidoPaterno, 'PEREZ');
  assert.equal(byHeader['Apellido Materno'], 'LOPEZ');
  assert.equal(byHeader['ID de ficha'], 'IDC-1');
});

test('rechaza un registro cuya jornada no coincide con el lote', () => {
  const { context, spreadsheet } = createRuntime();
  const result = post(context, payload({ jornada_id: 'J-2' }));
  assert.equal(result.ok, false);
  assert.equal(spreadsheet.main.rows.length, 1);
});
