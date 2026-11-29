function doGet(e) {
  return ContentService.createTextOutput("CMCounter Auto-Sync OK!");
}

function doPost(e) {
  var lock = LockService.getScriptLock();
  lock.waitLock(10000);
  try {
    var doc = DocumentApp.getActiveDocument();
    var body = doc.getBody();
    var data = JSON.parse(e.postData.contents);

    if (body.getText().trim() === "") {
      body.appendParagraph("timestamp,account,cycle_no,spins_to_3sym,raids_3pig,attacks_3hammer,triples_3spin,triples_3shield,sym_1_2_cnt,sym_after_triple,avg_sym_gap,prev_cycle,status_at_hit,source");
    }
    if (data.summary) {
      body.appendParagraph("\n=== TONG KET BACKTEST (" + data.account + ") ===\n" + data.summary);
    }
    if (data.cycle_row) {
      body.appendParagraph(data.cycle_row);
    }
    if (data.spin_logs && data.spin_logs.length > 0) {
      body.appendParagraph("[LOG VONG - " + data.account + " | Chu ky #" + data.cycle_no + "]\n" + data.spin_logs.join("\n"));
    }
    doc.saveAndClose();
    return ContentService.createTextOutput("OK");
  } catch (err) {
    return ContentService.createTextOutput("ERR: " + err.toString());
  } finally {
    lock.releaseLock();
  }
}
