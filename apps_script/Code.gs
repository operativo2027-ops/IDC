/**
 * Receptor IDC para un Web App de Google Apps Script.
 *
 * Configura en Project Settings > Script properties:
 *   IDC_SHEET_ID   = ID de la hoja destino
 *   IDC_SHEET_NAME = nombre de la pestaña principal (opcional)
 */
var DEFAULT_SHEET_ID = '1qhGemfuSm6j4_BRP24Vpnudwn1gSN6RAQDUPeDAUznw';
function doPost(e) {
  var lock = LockService.getScriptLock();
  lock.waitLock(30000);

  try {
    var payload = JSON.parse(e.postData.contents || '{}');
    validatePayload_(payload);

    var requestId = String(payload.request_id);
    var properties = PropertiesService.getScriptProperties();
    var requestKey = 'IDC_REQUEST_' + requestId;
    var previous = properties.getProperty(requestKey);
    if (previous) {
      return json_({
        ok: true,
        duplicate_request: true,
        request_id: requestId,
        inserted: 0,
        message: 'El lote ya había sido procesado.'
      });
    }

    var sheetId = properties.getProperty('IDC_SHEET_ID') || DEFAULT_SHEET_ID;
    var sheetName = properties.getProperty('IDC_SHEET_NAME') || 'IDC_REGISTROS';
    var spreadsheet = SpreadsheetApp.openById(sheetId);
    var sheet = spreadsheet.getSheetByName(sheetName) || spreadsheet.insertSheet(sheetName);
    var dedupeSheet = spreadsheet.getSheetByName('IDC_DEDUPE') || spreadsheet.insertSheet('IDC_DEDUPE');
    ensureHeaders_(sheet, [
      'Nombre', 'apellidoPaterno', 'Apellido Materno', 'CURP', 'Clave de elector',
      'Numero Telefónico', 'calle', 'numero de domicilio', 'Colonia', 'CP',
      'Sección', 'Municipio', 'Referente'
    ]);
    ensureHeaders_(dedupeSheet, ['dedupe_key', 'record_id', 'request_id', 'received_at']);

    var existing = existingDedupeKeys_(dedupeSheet);
    var rows = [];
    var dedupeRows = [];
    var duplicates = [];
    var now = new Date();

    payload.records.forEach(function(record) {
      validateRecord_(record);
      var key = String(record.dedupe_key);
      if (existing.has(key)) {
        duplicates.push({record_id: record.id, dedupe_key: key});
        return;
      }
      existing.add(key);
      rows.push([
        record.nombre || '',
        record.paterno || '',
        record.materno || '',
        record.curp || '',
        record.clave_elector || '',
        record.numero_telefonico || '',
        record.calle || '',
        record.numero_domicilio || '',
        record.colonia || '',
        record.cp || '',
        record.seccion || '',
        record.municipio || record.municipio_inegi || '',
        record.referente || ''
      ]);
      dedupeRows.push([key, record.id, requestId, now]);
    });

    if (rows.length) {
      sheet.getRange(sheet.getLastRow() + 1, 1, rows.length, rows[0].length).setValues(rows);
      dedupeSheet.getRange(dedupeSheet.getLastRow() + 1, 1, dedupeRows.length, dedupeRows[0].length)
        .setValues(dedupeRows);
    }

    properties.setProperty(requestKey, JSON.stringify({
      request_id: requestId,
      received_at: now.toISOString(),
      inserted: rows.length
    }));

    return json_({
      ok: true,
      duplicate_request: false,
      request_id: requestId,
      inserted: rows.length,
      duplicates: duplicates
    });
  } catch (error) {
    return json_({ok: false, error: String(error && error.message || error)});
  } finally {
    lock.releaseLock();
  }
}

function doGet() {
  return json_({ok: true, service: 'IDC', message: 'Endpoint activo.'});
}

function validatePayload_(payload) {
  if (payload.action !== 'upsert_records') throw new Error('Acción no soportada.');
  if (!payload.request_id) throw new Error('Falta request_id.');
  if (!payload.jornada_id) throw new Error('Falta jornada_id.');
  if (!Array.isArray(payload.records) || !payload.records.length) throw new Error('records está vacío.');
}

function validateRecord_(record) {
  if (!record.id || !record.dedupe_key || !record.filename) {
    throw new Error('Cada registro requiere id, dedupe_key y filename.');
  }
}

function ensureHeaders_(sheet, headers) {
  if (sheet.getLastRow() === 0) sheet.getRange(1, 1, 1, headers.length).setValues([headers]);
}

function existingDedupeKeys_(sheet) {
  var result = new Set();
  var lastRow = sheet.getLastRow();
  if (lastRow < 2) return result;
  sheet.getRange(2, 1, lastRow - 1, 1).getValues().forEach(function(row) {
    if (row[0]) result.add(String(row[0]));
  });
  return result;
}

function json_(value) {
  return ContentService.createTextOutput(JSON.stringify(value))
    .setMimeType(ContentService.MimeType.JSON);
}
