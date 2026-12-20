package com.kanban.backend.service;

import com.kanban.backend.dto.*;
import com.kanban.backend.entity.Board;
import com.kanban.backend.entity.BoardColumn;
import com.kanban.backend.entity.Card;
import com.kanban.backend.entity.User;
import com.kanban.backend.repository.BoardColumnRepository;
import com.kanban.backend.repository.BoardRepository;
import com.kanban.backend.repository.CardRepository;
import com.kanban.backend.repository.UserRepository;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

import java.util.List;
import java.util.Map;
import java.util.stream.Collectors;

/** Boards: list, create (with 3 default columns), open, delete. Only the owner can see a board. */
@Service
public class BoardService {

    static final List<String> DEFAULT_COLUMNS = List.of("To Do", "In Progress", "Done");

    private final BoardRepository boards;
    private final BoardColumnRepository columns;
    private final CardRepository cards;
    private final UserRepository users;
    private final LedgerService ledger;

    public BoardService(BoardRepository boards, BoardColumnRepository columns, CardRepository cards,
                        UserRepository users, LedgerService ledger) {
        this.boards = boards;
        this.columns = columns;
        this.cards = cards;
        this.users = users;
        this.ledger = ledger;
    }

    @Transactional(readOnly = true)
    public List<BoardSummaryDto> listMine(String username) {
        User me = currentUser(username);
        return boards.findByOwnerId(me.getId()).stream()
                .map(b -> new BoardSummaryDto(b.getId(), b.getName()))
                .toList();
    }

    @Transactional
    public BoardSummaryDto create(BoardRequest request, String username) {
        Board board = new Board();
        board.setName(request.name().trim());
        board.setOwner(currentUser(username));
        boards.save(board);

        for (int i = 0; i < DEFAULT_COLUMNS.size(); i++) {
            BoardColumn column = new BoardColumn();
            column.setBoard(board);
            column.setName(DEFAULT_COLUMNS.get(i));
            column.setSortOrder(i + 1);
            columns.save(column);
        }
        return new BoardSummaryDto(board.getId(), board.getName());
    }

    @Transactional(readOnly = true)
    public BoardDetailDto getDetail(Long boardId, String username) {
        Board board = requireOwnedBoard(boardId, username);
        Map<Long, List<CardDto>> cardsByColumn = cards.findByColumnBoardIdOrderBySortOrder(boardId).stream()
                .map(BoardService::toDto)
                .collect(Collectors.groupingBy(CardDto::columnId));

        List<ColumnDto> columnDtos = columns.findByBoardIdOrderBySortOrder(boardId).stream()
                .map(c -> new ColumnDto(c.getId(), c.getName(), c.getSortOrder(),
                        cardsByColumn.getOrDefault(c.getId(), List.of())))
                .toList();
        return new BoardDetailDto(board.getId(), board.getName(), columnDtos);
    }

    /** Deletes the board with its cards and columns. Each card deletion is logged in the ledger first. */
    @Transactional
    public void delete(Long boardId, String username) {
        Board board = requireOwnedBoard(boardId, username);
        List<Card> boardCards = cards.findByColumnBoardIdOrderBySortOrder(boardId);
        for (Card card : boardCards) {
            ledger.record(card.getId(), boardId, "DELETE", username,
                    LedgerService.json("title", card.getTitle(), "reason", "board deleted"));
        }
        // Children first, so no loaded object points to a deleted parent
        cards.deleteAll(boardCards);
        columns.deleteAll(columns.findByBoardIdOrderBySortOrder(boardId));
        boards.delete(board);
    }

    /** Returns the board if it exists and belongs to this user, otherwise 404. */
    public Board requireOwnedBoard(Long boardId, String username) {
        Board board = boards.findWithOwnerById(boardId)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "Board not found"));
        if (!board.getOwner().getUsername().equals(username)) {
            throw new ResponseStatusException(HttpStatus.NOT_FOUND, "Board not found");
        }
        return board;
    }

    public User currentUser(String username) {
        return users.findByUsername(username)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.UNAUTHORIZED, "Unknown user"));
    }

    public static CardDto toDto(Card card) {
        User assignee = card.getAssignee();
        return new CardDto(
                card.getId(),
                card.getColumn().getId(),
                card.getTitle(),
                card.getDescription(),
                card.getSortOrder(),
                assignee == null ? null : assignee.getId(),
                assignee == null ? null : assignee.getUsername(),
                card.getUpdatedAt());
    }
}
