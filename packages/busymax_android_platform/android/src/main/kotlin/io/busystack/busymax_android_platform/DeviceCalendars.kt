package io.busystack.busymax_android_platform

import android.content.ContentProviderOperation as Op
import android.content.ContentResolver
import android.content.ContentUris
import android.content.ContentValues
import android.content.OperationApplicationException
import android.database.Cursor
import android.net.Uri
import android.provider.CalendarContract
import android.provider.CalendarContract.Attendees as A
import android.provider.CalendarContract.Calendars as C
import android.provider.CalendarContract.Events as E
import android.provider.CalendarContract.Instances as I
import android.provider.CalendarContract.Reminders as R

internal object DeviceCalendarPolicy {
    const val DAY = 86_400_000L

    fun duration(start: Long, end: Long, allDay: Boolean): String {
        require(end > start)
        if (!allDay) return "PT${(end - start) / 1000}S"
        require(start % DAY == 0L && end % DAY == 0L)
        return "P${(end - start) / DAY}D"
    }

    fun writable(access: Int, synced: Boolean, local: Boolean) =
        access >= C.CAL_ACCESS_CONTRIBUTOR && (synced || local)

    // AOSP re-expands only the exception row when a series lacks a sync
    // identifier. Its other instances then disappear from system calendars.
    fun supportsException(rule: String?, seriesSyncId: String?) =
        !rule.isNullOrBlank() && !seriesSyncId.isNullOrBlank()
}

internal class UncertainCalendarCreation : IllegalStateException()
internal class RejectedCalendarCreation : IllegalStateException()

/** Ordinary app operations only. No adapter flags, account changes or remote calls. */
internal class DeviceCalendars(private val resolver: ContentResolver) {
    private fun query(uri: Uri, fields: Array<String>, where: String? = null,
                      args: Array<String>? = null): List<Map<String, Any?>> {
        val cursor = checkNotNull(resolver.query(uri, fields, where, args, null))
        return cursor.use {
            val columns = fields.map(it::getColumnIndexOrThrow)
            buildList {
                while (it.moveToNext()) {
                    val row = mutableMapOf<String, Any?>()
                    for ((i, col) in columns.withIndex()) {
                        row[fields[i]] = when (it.getType(col)) {
                            Cursor.FIELD_TYPE_NULL -> null
                            Cursor.FIELD_TYPE_INTEGER -> it.getLong(col)
                            else -> it.getString(col)
                        }
                    }
                    add(row)
                }
            }
        }
    }

    fun calendars() = query(C.CONTENT_URI, arrayOf(C._ID, C.ACCOUNT_TYPE, C.ACCOUNT_NAME,
        C.NAME, C.OWNER_ACCOUNT, C.CALENDAR_DISPLAY_NAME, C.CALENDAR_COLOR, C.CALENDAR_TIME_ZONE,
        C.CALENDAR_ACCESS_LEVEL, C.SYNC_EVENTS, C.MAX_REMINDERS, C.ALLOWED_REMINDERS),
        "${C.CALENDAR_ACCESS_LEVEL} >= ?", arrayOf(C.CAL_ACCESS_READ.toString())).map { row ->
        val local = row[C.ACCOUNT_TYPE] == CalendarContract.ACCOUNT_TYPE_LOCAL
        val synced = row[C.SYNC_EVENTS].toString() == "1"
        val access = row[C.CALENDAR_ACCESS_LEVEL].toString().toInt()
        mapOf("id" to row[C._ID].toString(), "type" to row[C.ACCOUNT_TYPE], "account" to row[C.ACCOUNT_NAME],
            "owner" to row[C.OWNER_ACCOUNT], "name" to row[C.NAME], "title" to row[C.CALENDAR_DISPLAY_NAME],
            "color" to row[C.CALENDAR_COLOR], "zone" to row[C.CALENDAR_TIME_ZONE],
            "active" to (local || synced), "writable" to DeviceCalendarPolicy.writable(access, synced, local),
            "alerts" to ((row[C.MAX_REMINDERS].toString().toIntOrNull() ?: 0) > 0 &&
                row[C.ALLOWED_REMINDERS].toString().split(',').contains(R.METHOD_ALERT.toString())))
    }

    private fun verify(source: Map<*, *>, write: Boolean = false): String {
        val current = calendars().single { row ->
            listOf("type","account","id","owner","name").all { row[it] == source[it] }
        }
        check(current["active"] == true && (!write || current["writable"] == true))
        if (write && source["alerts"] == true) check(current["alerts"] == true)
        return current["id"] as String
    }

    private val eventFields = arrayOf(E._ID, E.CALENDAR_ID, E.TITLE, E.DESCRIPTION, E.EVENT_LOCATION,
        E.DTSTART, E.DTEND, E.DURATION, E.EVENT_TIMEZONE, E.EVENT_END_TIMEZONE, E.ALL_DAY,
        E.RRULE, E.RDATE, E.EXDATE, E.EXRULE, E.ORIGINAL_ID, E.ORIGINAL_INSTANCE_TIME,
        E.STATUS, E.ORGANIZER, E.SELF_ATTENDEE_STATUS, E.HAS_ALARM, E.HAS_ATTENDEE_DATA,
        E.UID_2445, E.GUESTS_CAN_MODIFY, E.IS_ORGANIZER, E._SYNC_ID, E.ORIGINAL_SYNC_ID)
    private val reminderFields = arrayOf(R.EVENT_ID, R.MINUTES, R.METHOD)
    private val attendeeFields = arrayOf(A.EVENT_ID, A.ATTENDEE_EMAIL, A.ATTENDEE_NAME,
        A.ATTENDEE_TYPE, A.ATTENDEE_RELATIONSHIP, A.ATTENDEE_STATUS)

    fun occurrences(source: Map<*, *>, start: Long, end: Long): List<Map<String, Any?>> {
        require(end > start && end - start <= 750 * DeviceCalendarPolicy.DAY)
        val calendar = verify(source)
        val builder = I.CONTENT_URI.buildUpon()
        ContentUris.appendId(builder, start)
        ContentUris.appendId(builder, end)
        val instances = query(builder.build(), arrayOf(I.EVENT_ID, I.BEGIN, I.END),
            "${I.CALENDAR_ID} = ?", arrayOf(calendar))
        val ids = instances.map { it[I.EVENT_ID].toString() }.distinct()
        fun related(uri: Uri, fields: Array<String>, key: String) = ids.chunked(400).flatMap { group ->
            val filter = "$key IN (${group.joinToString { "?" }})"
            query(uri, fields, filter, group.toTypedArray())
        }.groupBy { it[key] }
        val events = related(E.CONTENT_URI, eventFields, E._ID)
        val reminders = related(R.CONTENT_URI, reminderFields, R.EVENT_ID)
        val attendees = related(A.CONTENT_URI, attendeeFields, A.EVENT_ID)
        val result = instances.mapNotNull { instance ->
            val id = instance[I.EVENT_ID]
            val event = events.getValue(id).single()
            check(event[E.CALENDAR_ID].toString() == calendar)
            if (event[E.STATUS] == E.STATUS_CANCELED.toLong()) return@mapNotNull null
            mapOf("begin" to instance[I.BEGIN], "end" to instance[I.END], "event" to event,
                "reminders" to reminders[id].orEmpty(), "attendees" to attendees[id].orEmpty())
        }
        verify(source)
        return result
    }

    // All related writes are one local transaction. The adapter owns later delivery.
    fun mutate(args: Map<*, *>, onBatchStart: () -> Unit) {
        val source = args["source"] as Map<*, *>
        val calendar = verify(source, true)
        val expected = args["event"] as? Map<*, *>
        val id = expected?.get(E._ID) as? Long ?: (expected?.get(E._ID) as? Int)?.toLong()
        val deleting = args["delete"] == true
        val marker = (args["creationMarker"] as? String)?.let {
            require(expected == null && !deleting && it.matches(Regex("[0-9a-f]{64}")))
            "busymax:device-calendar-creation:$it"
        }
        val markerSelection = "${E.CALENDAR_ID}=? AND ${E.CUSTOM_APP_URI}=?"
        if (args["recoverCreation"] == true) {
            checkNotNull(marker)
            val matches = query(E.CONTENT_URI, arrayOf(E._ID), "$markerSelection AND ${E.DELETED}=0",
                arrayOf(calendar, marker))
            if (matches.size != 1) throw UncertainCalendarCreation()
            return
        }
        // Recheck the identity in the provider transaction. A provider reset
        // can recycle the numeric calendar ID between discovery and the write.
        val operations = arrayListOf(
            Op.newAssertQuery(ContentUris.withAppendedId(C.CONTENT_URI, calendar.toLong()))
                .withValue(C.ACCOUNT_TYPE, source["type"])
                .withValue(C.ACCOUNT_NAME, source["account"])
                .withValue(C.OWNER_ACCOUNT, source["owner"])
                .withValue(C.NAME, source["name"])
                .withExpectedCount(1).build()
        )
        val existing = id?.let { ContentUris.withAppendedId(E.CONTENT_URI, it) }
        if (existing != null) {
            val current = query(existing, eventFields).single()
            check(current[E.CALENDAR_ID].toString() == calendar && eventFields.all {
                current[it]?.toString() == expected?.get(it)?.toString()
            })
            check(current[E.IS_ORGANIZER] == 1L || !deleting && current[E.GUESTS_CAN_MODIFY] == 1L || current[E.ORGANIZER] == null)
            val assertion = Op.newAssertQuery(existing).withExpectedCount(1)
            for (key in eventFields) assertion.withValue(key, current[key])
            operations.add(assertion.build())
        } else check(!deleting && expected == null)
        val occurrence = args["occurrence"] == true && expected?.get(E.ORIGINAL_ID) == null
        val values = ContentValues()
        val insert = existing == null || occurrence
        if (occurrence) {
            check(existing != null && DeviceCalendarPolicy.supportsException(
                expected?.get(E.RRULE) as? String, expected?.get(E._SYNC_ID) as? String))
            val original = (args["original"] as Number).toLong()
            // An external app can move the instance without changing the
            // master. Never create a second exception from a stale projection.
            operations.add(Op.newAssertQuery(E.CONTENT_URI).withSelection(
                "${E.ORIGINAL_ID}=? AND ${E.ORIGINAL_INSTANCE_TIME}=? AND ${E.DELETED}=0",
                arrayOf(id.toString(), original.toString())).withExpectedCount(0).build())
            values.put(E.ORIGINAL_INSTANCE_TIME, original)
            if (deleting) values.put(E.STATUS, E.STATUS_CANCELED)
        }
        if (expected?.get(E.ORIGINAL_ID) != null) {
            check(!expected[E.ORIGINAL_SYNC_ID]?.toString().isNullOrBlank())
        }
        if (existing == null) values.put(E.CALENDAR_ID, calendar.toLong())
        if (marker != null) {
            operations.add(Op.newAssertQuery(E.CONTENT_URI)
                .withSelection(markerSelection, arrayOf(calendar, marker))
                .withExpectedCount(0).build())
            values.put(E.CUSTOM_APP_URI, marker)
        }
        for (field in listOf(E.TITLE, E.DESCRIPTION, E.EVENT_LOCATION)) {
            if (args.containsKey(field)) values.put(field, args[field] as? String)
        }
        val series = !occurrence && (args["rule"] != null || expected?.get(E.RRULE) != null || expected?.get(E.RDATE) != null)
        if (existing == null && series) values.put(E.RRULE, args["rule"] as String)
        if (args.containsKey("start")) {
            val start = (args["start"] as Number).toLong()
            val end = (args["end"] as Number).toLong()
            val allDay = args["allDay"] == true
            val duration = DeviceCalendarPolicy.duration(start, end, allDay)
            // Never re-anchor a series at an arbitrary displayed occurrence.
            check(!series || existing == null || start == expected?.get(E.DTSTART)?.toString()?.toLong())
            values.put(E.DTSTART, start)
            values.put(E.ALL_DAY, if (allDay) 1 else 0)
            values.put(E.EVENT_TIMEZONE, if (allDay) "UTC" else args["zone"] as String)
            // CONTENT_EXCEPTION_URI derives DTEND from DURATION, even
            // though the resulting row is a non-recurring event.
            if (series || occurrence) values.put(E.DURATION, duration)
            else values.put(E.DTEND, end)
            if (!series) {
                values.put(E.EVENT_END_TIMEZONE, if (allDay) "UTC" else args["endZone"] as String)
            }
        }
        val index = operations.size
        when {
            occurrence -> operations.add(Op.newInsert(ContentUris.withAppendedId(E.CONTENT_EXCEPTION_URI, id!!)).withValues(values).build())
            existing == null -> operations.add(Op.newInsert(E.CONTENT_URI).withValues(values).build())
            deleting && expected?.get(E.ORIGINAL_ID) != null -> operations.add(
                Op.newUpdate(existing).withValue(E.STATUS, E.STATUS_CANCELED).withExpectedCount(1).build())
            deleting -> operations.add(Op.newDelete(existing).withExpectedCount(1).build())
            values.size() > 0 -> operations.add(Op.newUpdate(existing).withValues(values).withExpectedCount(1).build())
        }
        if (!deleting && args.containsKey("minutes")) {
            check(source["alerts"] == true && !occurrence)
            if (!insert) {
                val reminders = args["reminders"] as List<*>
                val alertMinutes = reminders.map { it as Map<*, *> }
                    .filter { (it[R.METHOD] as Number).toInt() == R.METHOD_ALERT }
                    .map { (it[R.MINUTES] as Number).toInt() }
                val selection = "${R.EVENT_ID}=? AND ${R.METHOD}=?"
                val selectionArgs = arrayOf(id.toString(), R.METHOD_ALERT.toString())
                // Assert the multiset in the same transaction as replacement.
                // Counts alone miss another app changing the alert time.
                operations.add(Op.newAssertQuery(R.CONTENT_URI)
                    .withSelection(selection, selectionArgs)
                    .withExpectedCount(alertMinutes.size).build())
                for ((minute, count) in alertMinutes.groupingBy { it }.eachCount()) {
                    operations.add(Op.newAssertQuery(R.CONTENT_URI)
                        .withSelection("$selection AND ${R.MINUTES}=?", selectionArgs + minute.toString())
                        .withExpectedCount(count).build())
                }
                operations.add(Op.newDelete(R.CONTENT_URI)
                    .withSelection(selection, selectionArgs)
                    .withExpectedCount(alertMinutes.size).build())
            }
            val minutes = (args["minutes"] as Number).toInt()
            if (minutes >= 0) {
                val alarm = Op.newInsert(R.CONTENT_URI).withValue(R.METHOD, R.METHOD_ALERT).withValue(R.MINUTES, minutes)
                if (insert) alarm.withValueBackReference(R.EVENT_ID, index) else alarm.withValue(R.EVENT_ID, id)
                operations.add(alarm.build())
            }
        }
        onBatchStart()
        val results = try {
            resolver.applyBatch(CalendarContract.AUTHORITY, operations)
        } catch (error: OperationApplicationException) {
            if (marker == null) throw error
            // Calendar Provider runs this batch in a transaction without
            // yielding. Check for an existing marker before allowing a retry.
            if (query(E.CONTENT_URI, arrayOf(E._ID), markerSelection, arrayOf(calendar, marker)).isNotEmpty())
                throw UncertainCalendarCreation()
            throw RejectedCalendarCreation()
        }
        if (marker != null && results.getOrNull(index)?.uri == null)
            throw UncertainCalendarCreation()
    }
}
