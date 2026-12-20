package com.kanban.backend.service;

import com.kanban.backend.dto.LedgerEntryDto;
import com.kanban.backend.dto.VerifyResultDto;
import org.springframework.dao.DataAccessException;
import org.springframework.jdbc.core.ConnectionCallback;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.stereotype.Service;

import java.sql.CallableStatement;
import java.sql.Timestamp;
import java.sql.Types;
import java.util.List;
import java.util.Optional;

/**
 * Everything about the card_ledger table: the tamper-evident history of card actions.
 *
 * The database does the security work (see db/init/02-ledger.sql):
 *  - a trigger computes each row's SHA-256 hash, chained to the previous row
 *  - triggers and privileges refuse UPDATE and DELETE
 *  - the stored procedure verify_card_ledger recomputes the whole chain
 *
 * This class only INSERTs and SELECTs, with plain SQL (no JPA entity on purpose).
 */
@Service
public class LedgerService {

    private final JdbcTemplate jdbc;

    public LedgerService(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /**
     * Adds one history row. Called inside the same transaction as the card change,
     * so either both are saved or neither is. The hashes are filled in by the database trigger.
     */
    public void record(Long cardId, Long boardId, String action, String actor, String details) {
        jdbc.update(
                "INSERT INTO card_ledger (card_id, board_id, action, actor, details) VALUES (?, ?, ?, ?, ?)",
                cardId, boardId, action, actor, details);
    }

    /** All history rows of one card, oldest first. */
    public List<LedgerEntryDto> historyOfCard(Long cardId) {
        return jdbc.query(SELECT_ENTRIES + " WHERE card_id = ? ORDER BY id", ENTRY_MAPPER, cardId);
    }

    /** All history rows of one board, newest first. */
    public List<LedgerEntryDto> historyOfBoard(Long boardId) {
        return jdbc.query(SELECT_ENTRIES + " WHERE board_id = ? ORDER BY id DESC", ENTRY_MAPPER, boardId);
    }

    /** The board a card belonged to, read from its history (works even after the card is deleted). */
    public Optional<Long> boardIdOfCard(Long cardId) {
        List<Long> ids = jdbc.queryForList(
                "SELECT board_id FROM card_ledger WHERE card_id = ? ORDER BY id LIMIT 1", Long.class, cardId);
        return ids.stream().findFirst();
    }

    /**
     * Calls the stored procedure verify_card_ledger, which recomputes the hashes
     * and checks that each row points to the one before it.
     *
     * @param full true = check every row (slow on a big ledger);
     *             false = only the rows added since the last successful check (fast)
     */
    public VerifyResultDto verify(boolean full) {
        long total = jdbc.queryForObject("SELECT COUNT(*) FROM card_ledger", Long.class);
        try {
            long[] result = jdbc.execute((ConnectionCallback<long[]>) con -> {
                try (CallableStatement cs = con.prepareCall("{CALL verify_card_ledger(?, ?, ?)}")) {
                    cs.setBoolean(1, full);                     // full or quick check
                    cs.registerOutParameter(2, Types.BIGINT);   // rows verified
                    cs.registerOutParameter(3, Types.BIGINT);   // first tampered row, or NULL
                    cs.execute();
                    long verified = cs.getLong(2);
                    long firstBad = cs.getLong(3);
                    return new long[]{verified, cs.wasNull() ? 0 : firstBad};
                }
            });
            long verified = result[0];
            long firstBad = result[1];
            if (firstBad == 0) {
                String message = full
                        ? "All " + verified + " ledger rows verified. History is intact."
                        : verified + " new row(s) verified since the last check. History is intact.";
                return new VerifyResultDto(true, full, verified, total, message);
            }
            return new VerifyResultDto(false, full, verified, total,
                    "Tampering detected at block #" + firstBad + ". Rows after it can no longer be trusted.");
        } catch (DataAccessException ex) {
            return new VerifyResultDto(false, full, 0, total,
                    "Verification failed: " + ex.getMostSpecificCause().getMessage());
        }
    }

    /** Builds a small JSON object for the details column, e.g. json("from", "To Do", "to", "Done"). */
    public static String json(Object... keyValues) {
        StringBuilder sb = new StringBuilder("{");
        for (int i = 0; i + 1 < keyValues.length; i += 2) {
            if (i > 0) sb.append(',');
            sb.append('"').append(escape(String.valueOf(keyValues[i]))).append("\":");
            Object value = keyValues[i + 1];
            if (value == null) sb.append("null");
            else if (value instanceof Number || value instanceof Boolean) sb.append(value);
            else sb.append('"').append(escape(value.toString())).append('"');
        }
        return sb.append('}').toString();
    }

    private static String escape(String s) {
        StringBuilder out = new StringBuilder();
        for (char c : s.toCharArray()) {
            switch (c) {
                case '"' -> out.append("\\\"");
                case '\\' -> out.append("\\\\");
                case '\n' -> out.append("\\n");
                case '\r' -> out.append("\\r");
                case '\t' -> out.append("\\t");
                default -> {
                    if (c < 0x20) out.append(String.format("\\u%04x", (int) c));
                    else out.append(c);
                }
            }
        }
        return out.toString();
    }

    private static final String SELECT_ENTRIES =
            "SELECT id, card_id, board_id, action, actor, details, created_at, prev_hash, row_hash FROM card_ledger";

    private static final RowMapper<LedgerEntryDto> ENTRY_MAPPER = (rs, rowNum) -> {
        Timestamp created = rs.getTimestamp("created_at");
        return new LedgerEntryDto(
                rs.getLong("id"),
                rs.getLong("card_id"),
                rs.getLong("board_id"),
                rs.getString("action"),
                rs.getString("actor"),
                rs.getString("details"),
                created == null ? null : created.toLocalDateTime(),
                rs.getString("prev_hash"),
                rs.getString("row_hash"));
    };
}
