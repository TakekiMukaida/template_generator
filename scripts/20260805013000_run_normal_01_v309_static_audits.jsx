// v309候補を変更せず、既存の厳格監査を順に実行して結果を集約する。
(function () {
  function parseJson(text) {
    var cleaned = String(text || "").replace(/^\uFEFF/, "");
    if (typeof JSON !== "undefined" && JSON.parse) return JSON.parse(cleaned);
    return eval("(" + cleaned + ")");
  }

  function escapeJson(text) {
    return String(text)
      .replace(/\\/g, "\\\\")
      .replace(/"/g, '\\"')
      .replace(/\r/g, "\\r")
      .replace(/\n/g, "\\n")
      .replace(/\t/g, "\\t");
  }

  function stringify(value) {
    if (value === null || value === undefined) return "null";
    if (typeof value === "string") return '"' + escapeJson(value) + '"';
    if (typeof value === "number") return isFinite(value) ? String(value) : "null";
    if (typeof value === "boolean") return value ? "true" : "false";
    if (value instanceof Array) {
      var arrayParts = [];
      for (var arrayIndex = 0; arrayIndex < value.length; arrayIndex += 1) {
        arrayParts.push(stringify(value[arrayIndex]));
      }
      return "[" + arrayParts.join(",") + "]";
    }
    var objectParts = [];
    for (var key in value) {
      if (value.hasOwnProperty(key)) {
        objectParts.push(stringify(key) + ":" + stringify(value[key]));
      }
    }
    return "{" + objectParts.join(",") + "}";
  }

  function readText(file) {
    file.encoding = "UTF-8";
    if (!file.open("r")) throw new Error("Cannot read file: " + file.fsName);
    var value = file.read();
    file.close();
    return value;
  }

  function readJson(file) {
    return parseJson(readText(file));
  }

  function ensureFolder(folder) {
    if (folder.exists) return;
    if (!folder.parent.exists) ensureFolder(folder.parent);
    if (!folder.create()) throw new Error("Cannot create folder: " + folder.fsName);
  }

  function writeJson(file, payload) {
    ensureFolder(file.parent);
    file.encoding = "UTF-8";
    if (!file.open("w")) throw new Error("Cannot write file: " + file.fsName);
    file.write(stringify(payload));
    file.close();
  }

  function resolveFile(baseFolder, relativePath) {
    return new File(baseFolder.fsName + "/" + String(relativePath || ""));
  }

  function evaluateAudit(source, auditArguments) {
    return (function (arguments) {
      return eval(source);
    }(auditArguments));
  }

  function openDocuments() {
    var records = [];
    for (var index = 0; index < app.documents.length; index += 1) {
      var documentRef = app.documents[index];
      var path = "";
      try { path = documentRef.fullName.fsName; } catch (_) {}
      records.push({ name: String(documentRef.name || ""), path: path });
    }
    return records;
  }

  var runnerFile = new File($.fileName);
  var baseFolder = runnerFile.parent;
  var configFile = resolveFile(baseFolder, "static-audits.config.json");
  var config = readJson(configFile);
  var summaryFile = resolveFile(baseFolder, config.summaryOutput);
  var beforeDocuments = openDocuments();
  var records = [];
  var overallStatus = "pass";
  try {
    for (var index = 0; index < config.audits.length; index += 1) {
      var audit = config.audits[index];
      var scriptFile = resolveFile(baseFolder, audit.script);
      var auditConfigFile = resolveFile(baseFolder, audit.config);
      var outputFile = resolveFile(baseFolder, audit.output);
      var result = evaluateAudit(readText(scriptFile), [auditConfigFile.fsName]);
      var report = readJson(outputFile);
      var status = report.status === "pass" && (!report.issues || report.issues.length === 0)
        ? "pass"
        : "fail";
      if (status !== "pass") overallStatus = "fail";
      records.push({
        id: String(audit.id),
        status: status,
        script: scriptFile.fsName,
        scriptSha256: String(audit.scriptSha256),
        config: auditConfigFile.fsName,
        output: outputFile.fsName,
        result: String(result || ""),
        issues: report.issues || []
      });
    }
  } catch (error) {
    overallStatus = "fail";
    records.push({
      id: "runner",
      status: "fail",
      error: String(error),
      errorLine: error && error.line ? Number(error.line) : null
    });
  }
  var afterDocuments = openDocuments();
  if (beforeDocuments.length !== 0 || afterDocuments.length !== 0) overallStatus = "fail";
  writeJson(summaryFile, {
    status: overallStatus,
    version: String(config.version),
    candidateAi: resolveFile(baseFolder, config.candidateAi).fsName,
    candidateAiSha256: String(config.candidateAiSha256),
    auditSourceCommit: String(config.auditSourceCommit),
    beforeDocuments: beforeDocuments,
    afterDocuments: afterDocuments,
    audits: records
  });
  return "normal-01 v309 static audits=" + overallStatus;
}());
