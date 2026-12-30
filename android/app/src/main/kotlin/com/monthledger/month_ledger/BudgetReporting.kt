package com.monthledger.month_ledger

import android.content.Context
import android.content.ContentProvider
import android.content.ContentValues
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import android.net.Uri
import android.os.Binder
import android.os.Build
import android.os.Bundle
import android.content.pm.PackageManager
import org.json.JSONArray
import org.json.JSONObject
import java.security.MessageDigest
import java.time.LocalDate
import java.time.Instant
import java.util.UUID

internal object BudgetGrant {
    const val CONSUMER = "com.centralreporting.central_reporting"
    private fun prefs(c: Context) = c.getSharedPreferences("reporting_grant", Context.MODE_PRIVATE)
    @Suppress("DEPRECATION") fun fingerprint(c: Context): String {
        val modern = Build.VERSION.SDK_INT >= 28
        val info = c.packageManager.getPackageInfo(CONSUMER, if (modern) PackageManager.GET_SIGNING_CERTIFICATES else PackageManager.GET_SIGNATURES)
        val signers = if (modern) info.signingInfo!!.apkContentsSigners else info.signatures!!
        require(signers.size == 1) { "Ambiguous consumer identity" }
        return MessageDigest.getInstance("SHA-256").digest(signers.single().toByteArray()).joinToString("") { "%02x".format(it.toInt() and 255) }
    }
    fun status(c: Context): Map<String, Any?> = mapOf("enabled" to prefs(c).getBoolean("enabled", false), "fingerprint" to runCatching { fingerprint(c) }.getOrNull(), "consumer" to CONSUMER)
    fun enable(c: Context, enabled: Boolean, expected: String?) {
        if (enabled) require(expected != null && fingerprint(c) == expected) { "Consumer identity changed" }
        check(prefs(c).edit().putBoolean("enabled", enabled).putString("pin", if (enabled) expected else null).putString("generation", UUID.randomUUID().toString()).commit())
    }
    fun authorize(c: Context, uid: Int): String {
        if (c.packageManager.getPackagesForUid(uid)?.singleOrNull() != CONSUMER) throw SecurityException("Unauthorized caller")
        if (!prefs(c).getBoolean("enabled", false) || prefs(c).getString("pin", null) != fingerprint(c)) throw SecurityException("Authorization required")
        return prefs(c).getString("generation", "")!!
    }
}

/** Reporting metadata is separate from the authoritative budget preferences. */
internal object BudgetReporting {
    private const val SOURCE = "month_ledger"
    private fun date(value: String): LocalDate = LocalDate.parse(value.take(10)).also { require(it.toString() == value.take(10)) }
    private fun array(value: JSONArray): List<JSONObject> = (0 until value.length()).map { value.getJSONObject(it) }
    private fun db(c: Context): SQLiteDatabase = c.openOrCreateDatabase("reporting_v1.db", Context.MODE_PRIVATE, null).apply {
        rawQuery("PRAGMA busy_timeout=10000",null).use { it.moveToFirst() }
        execSQL("CREATE TABLE IF NOT EXISTS revisions(seq INTEGER PRIMARY KEY AUTOINCREMENT, marker INTEGER)")
        execSQL("CREATE TABLE IF NOT EXISTS records(id TEXT PRIMARY KEY, day TEXT NOT NULL, revision INTEGER NOT NULL, modified TEXT NOT NULL, deleted INTEGER NOT NULL, data TEXT NOT NULL)")
    }
    private fun projected(c: Context): Map<String, Pair<String, JSONObject>> {
        val raw = c.getSharedPreferences("ledger", Context.MODE_PRIVATE).getString("data", null)
        val state = if (raw == null) JSONObject().put("categories", JSONArray()).put("entries", JSONArray()).put("plans", JSONObject()) else JSONObject(raw)
        require(raw == null || state.optInt("version") in 1..2) { "Update required" }
        val categories = array(state.getJSONArray("categories")).associateBy { it.getString("id") }
        val entries = array(state.getJSONArray("entries"))
        val plans = state.getJSONObject("plans")
        val months = (plans.keys().asSequence().toSet() + entries.map { date(it.getString("date")).toString().take(7) }).toSortedSet()
        val result = linkedMapOf<String, Pair<String, JSONObject>>()
        for (entry in entries) {
            val category = categories[entry.getString("category")] ?: error("Invalid category")
            val day = date(entry.getString("date")).toString()
            val data = JSONObject().put("kind", "transaction").put("name", category.getString("name"))
                .put("categoryId", category.getString("id")).put("isIncome", category.getBoolean("income"))
                .put("amountMinor", entry.getLong("cents")).put("moneyScale", 100).put("currencyLabel", "$")
                .put("note", entry.optString("note")).put("created", JSONObject.NULL).put("createdAtKnown", false)
            result["ml1:transaction:${entry.getString("id")}"] = day to data
        }
        for (month in months) {
            val start = LocalDate.parse("$month-01")
            val periodEntries = entries.filter { date(it.getString("date")).toString().startsWith(month) }
            val allocations = plans.optJSONObject(month) ?: JSONObject()
            fun total(income: Boolean) = periodEntries.filter { categories[it.getString("category")]!!.getBoolean("income") == income }.sumOf { it.getLong("cents") }
            val expenseIds = categories.values.filter { !it.getBoolean("income") }.map { it.getString("id") }
            val allocated = expenseIds.sumOf { allocations.optLong(it, 0) }
            val hasPlan = expenseIds.any { allocations.has(it) }
            val spent = total(false)
            val rows = JSONArray()
            for (category in categories.values) {
                val id = category.getString("id")
                val actual = periodEntries.filter { it.getString("category") == id }.sumOf { it.getLong("cents") }
                val row = JSONObject().put("id", id).put("name", category.getString("name")).put("income", category.getBoolean("income")).put("actual", actual / 100.0)
                if (allocations.has(id)) row.put("budgeted", allocations.getLong(id) / 100.0).put("remaining", (allocations.getLong(id) - actual) / 100.0)
                rows.put(row)
            }
            val data = JSONObject().put("kind", "monthlySummary").put("name", "Month Ledger • $month")
                .put("periodStart", start.toString()).put("periodEndExclusive", start.plusMonths(1).toString())
                .put("income", total(true) / 100.0).put("expenses", spent / 100.0).put("currencyLabel", "$")
                .put("categories", rows).put("created", JSONObject.NULL).put("createdAtKnown", false)
                .put("savingsTreatment", "Savings is a planned outgoing category; income minus expenses is not remaining budget.")
                .put("status", if (!hasPlan) "Insufficient information" else if (spent > allocated) "Over budget" else "On track")
            if (hasPlan) data.put("budgeted", allocated / 100.0).put("remaining", (allocated - spent) / 100.0)
            result["ml1:month:$month"] = start.toString() to data
        }
        return result
    }
    private fun capture(c: Context, database: SQLiteDatabase) {
        val current = projected(c)
        val old = database.rawQuery("SELECT * FROM records", null).use { cursor ->
            val map = mutableMapOf<String, Pair<String, Boolean>>()
            while (cursor.moveToNext()) map[cursor.getString(cursor.getColumnIndexOrThrow("id"))] = cursor.getString(cursor.getColumnIndexOrThrow("data")) to (cursor.getInt(cursor.getColumnIndexOrThrow("deleted")) == 1)
            map
        }
        val changed = current.filter { (id, value) -> old[id]?.first != value.second.toString() || old[id]?.second != false }
        val removed = old.filter { (id, value) -> id !in current && !value.second }
        if (changed.isEmpty() && removed.isEmpty()) return
        database.beginTransaction()
        try {
            val seq = database.insertOrThrow("revisions", null, ContentValues().apply { put("marker", 1) })
            val modified = Instant.now().toString()
            for ((id, value) in changed) database.insertWithOnConflict("records", null, ContentValues().apply {
                put("id", id); put("day", value.first); put("revision", seq); put("modified", modified); put("deleted", 0); put("data", value.second.toString())
            }, SQLiteDatabase.CONFLICT_REPLACE)
            for (id in removed.keys) database.update("records", ContentValues().apply { put("revision", seq); put("modified", modified); put("deleted", 1); put("data", "{}") }, "id=?", arrayOf(id))
            database.setTransactionSuccessful()
        } finally { database.endTransaction() }
    }
    /** Explicit source-owned file export; never grants another application access. */
    @Synchronized fun export(c: Context, start: String, end: String): String {
        require(java.time.temporal.ChronoUnit.DAYS.between(date(start), date(end)) in 1..366)
        val request = JSONObject().put("requestVersion",1).put("requestId",UUID.randomUUID().toString())
            .put("sourceId",SOURCE).put("operation","reports").put("pageSize",200)
            .put("period",JSONObject().put("start",start).put("endExclusive",end).put("zoneId",java.time.ZoneId.systemDefault().id))
        val records=JSONArray(); val reports=JSONArray(); val coverage=JSONArray(); var bytes=0
        do {
            val response=request(c,request,"source-owned-file-export")
            for (name in listOf("records","reports","coverage")) {
                val target=when(name){"records"->records;"reports"->reports;else->coverage}
                val items=response.getJSONArray(name)
                for(i in 0 until items.length()) {
                    val item=items.getJSONObject(i); bytes+=item.toString().toByteArray(Charsets.UTF_8).size
                    require(bytes<9000000) { "Choose a smaller export period" }; target.put(item)
                }
            }
            request.put("pageToken",response.get("nextPageToken"))
        } while(!request.isNull("pageToken"))
        return JSONObject().put("schemaVersion",1).put("records",records).put("reports",reports).put("coverage",coverage).toString()
    }
    private data class Snapshot(val owner: String, val scope: String, val response: JSONObject, val records: List<JSONObject>, val deadline: Long)
    private val snapshots = mutableMapOf<String, Snapshot>()
    @Synchronized fun request(c: Context, request: JSONObject, owner: String): JSONObject = db(c).use { database ->
        require(request.optInt("requestVersion") == 1 && request.optString("sourceId") == SOURCE && request.optString("requestId").length in 1..200)
        val requestedCategories = request.optJSONArray("categories")
        require(requestedCategories == null || (requestedCategories.length()==1 && requestedCategories.getString(0)=="budget"))
        capture(c, database)
        val checkpoint = database.rawQuery("SELECT COALESCE(MAX(seq),0) FROM revisions", null).use { it.moveToFirst(); it.getLong(0).toString() }
        val bounds = database.rawQuery("SELECT MIN(day), MAX(day) FROM records", null).use { it.moveToFirst(); (it.getString(0) ?: LocalDate.now().withDayOfMonth(1).toString()) to (it.getString(1) ?: LocalDate.now().toString()) }
        val response = JSONObject().put("responseVersion", 1).put("requestId", request.getString("requestId")).put("success", true)
            .put("source", JSONObject().put("id", SOURCE).put("interfaceVersion", 1).put("dataSchemaVersion", 1))
            .put("application", JSONObject().put("id", c.packageName).put("name", "Month Ledger").put("version", c.packageManager.getPackageInfo(c.packageName,0).versionName))
            .put("capabilities", JSONArray(listOf("rawRecords","completedReports","incrementalChanges","tombstones","pagination","historicalBounds")))
            .put("availableCategories", JSONArray(listOf("budget"))).put("availablePeriods", JSONArray().put(JSONObject().put("start", bounds.first).put("endExclusive", date(bounds.second).withDayOfMonth(1).plusMonths(1).toString())))
            .put("checkpoint", checkpoint).put("collectedAt", Instant.now().toString())
            .put("limitations", JSONArray(listOf("No bank accounts, balances or transfer record type exist in this source model.","Amounts are source-defined dollars and cents; no ISO currency code is recorded.","Legacy creation times are unknown; modification times identify reporting-index changes.")))
        if (request.getString("operation") == "describe") return@use response
        require(request.getString("operation") in listOf("reports", "changes"))
        val period = request.getJSONObject("period")
        val start = date(period.getString("start")); val end = date(period.getString("endExclusive"))
        require(end.isAfter(start) && period.getString("start") == start.toString() && period.getString("endExclusive") == end.toString())
        java.time.ZoneId.of(period.getString("zoneId"))
        val scope = period.toString() + request.optString("afterRevision", "")
        val token = if (request.isNull("pageToken")) null else request.getString("pageToken")
        val key: String; var offset: Int
        val snapshot: Snapshot
        if (token != null) {
            val parts = token.split(':'); require(parts.size == 2)
            key = parts[0]; offset = parts[1].toInt()
            snapshot = snapshots[key] ?: error("CHECKPOINT_EXPIRED")
            require(snapshot.owner == owner && snapshot.scope == scope && snapshot.response.getString("requestId")==request.getString("requestId") && snapshot.deadline > android.os.SystemClock.elapsedRealtime())
        } else {
            val after = if (request.getString("operation") == "changes" && !request.isNull("afterRevision")) request.getString("afterRevision").toLong() else -1L
            require(after <= checkpoint.toLong()) { "CHECKPOINT_EXPIRED" }
            val rows = database.rawQuery("SELECT * FROM records WHERE day>=? AND day<? AND revision>? ORDER BY id", arrayOf(start.toString(),end.toString(),after.toString())).use { cursor ->
                val list = mutableListOf<JSONObject>()
                while (cursor.moveToNext()) list.add(JSONObject().put("source", SOURCE).put("id",cursor.getString(0)).put("date",cursor.getString(1)).put("revision",cursor.getLong(2)).put("modified",cursor.getString(3)).put("deleted",cursor.getInt(4)==1).put("category","budget").put("data",JSONObject(cursor.getString(5))))
                list
            }
            val allTransactions = database.rawQuery("SELECT data FROM records WHERE day>=? AND day<? AND deleted=0",arrayOf(start.toString(),end.toString())).use { cursor ->
                val list=mutableListOf<JSONObject>();while(cursor.moveToNext()){ val item=JSONObject(cursor.getString(0));if(item.optString("kind")=="transaction")list.add(item) };list
            }
            val financial = JSONObject().put("financialModel","Monthly allocations and categorized transactions").put("currencyLabel","$")
                .put("incomeMinor",allTransactions.filter{it.getBoolean("isIncome")}.sumOf{it.getLong("amountMinor")})
                .put("expensesMinor",allTransactions.filter{!it.getBoolean("isIncome")}.sumOf{it.getLong("amountMinor")})
                .put("transactionCount",allTransactions.size).put("moneyScale",100)
            val reports = JSONArray().put(JSONObject().put("source",SOURCE).put("id","budget:$start:$end:$checkpoint").put("schemaVersion",1).put("created",response.getString("collectedAt")).put("period",period).put("content",financial))
            response.put("reports",reports).put("coverage",JSONArray().put(JSONObject().put("source",SOURCE).put("category","budget").put("start",start.toString()).put("endExclusive",end.toString()).put("state","complete").put("collected",response.getString("collectedAt"))))
            key = UUID.randomUUID().toString(); offset = 0
            snapshot = Snapshot(owner,scope,response,rows,android.os.SystemClock.elapsedRealtime()+300000)
            snapshots.entries.removeAll { it.value.deadline < android.os.SystemClock.elapsedRealtime() }
            if (snapshots.size >= 8) snapshots.remove(snapshots.keys.first())
            snapshots[key] = snapshot
        }
        require(offset in 0..snapshot.records.size)
        val size = request.optInt("pageSize",100); require(size in 1..200)
        val page = JSONArray(); var bytes = 0
        while (offset < snapshot.records.size && page.length() < size) {
            val row = snapshot.records[offset]; val length = row.toString().toByteArray().size
            require(length < 300000) { "Record too large; use export" }
            if (bytes + length > 300000) break
            page.put(row); offset++; bytes += length
        }
        val answer = JSONObject(snapshot.response.toString()).put("requestId",request.getString("requestId")).put("records",page)
        if (token != null) answer.put("reports",JSONArray()).put("coverage",JSONArray())
        answer.put("nextPageToken", if (offset < snapshot.records.size) "$key:$offset" else JSONObject.NULL)
        if (offset >= snapshot.records.size) snapshots.remove(key)
        answer
    }
}

class BudgetReportingProvider : ContentProvider() {
    override fun onCreate() = true
    override fun query(uri: Uri, projection: Array<out String>?, selection: String?, args: Array<out String>?, order: String?): Cursor = throw SecurityException("Read-only call endpoint")
    override fun insert(uri: Uri, values: ContentValues?): Uri = throw SecurityException("Read-only")
    override fun update(uri: Uri, values: ContentValues?, selection: String?, args: Array<out String>?) = throw SecurityException("Read-only")
    override fun delete(uri: Uri, selection: String?, args: Array<out String>?) = throw SecurityException("Read-only")
    override fun getType(uri: Uri): String = throw SecurityException("No files or database access")
    override fun call(method: String, arg: String?, extras: Bundle?): Bundle {
        val c = requireNotNull(context); val uid = Binder.getCallingUid()
        val generation = BudgetGrant.authorize(c,uid)
        var id = ""
        val response = try {
            require(arg != null && arg.length <= 16000)
            val request = JSONObject(arg); id = request.optString("requestId")
            require(method == request.getString("operation") && method in listOf("describe","reports","changes"))
            BudgetReporting.request(c,request,"$uid/$generation").also { check(generation == BudgetGrant.authorize(c,uid)) }
        } catch (e: Exception) {
            if (e is SecurityException) throw e
            val code = if (e.message == "CHECKPOINT_EXPIRED") "CHECKPOINT_EXPIRED" else "INVALID_REQUEST"
            JSONObject().put("responseVersion",1).put("requestId",id).put("success",false).put("error",JSONObject().put("code",code).put("message","Month Ledger could not complete this request; retry or update the source.").put("retryable",false))
        }
        return Bundle().apply { putString("response",response.toString()) }
    }
}
