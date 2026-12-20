package com.kanban.backend.service;

import com.kanban.backend.dto.*;
import com.kanban.backend.entity.Board;
import com.kanban.backend.entity.BoardColumn;
import com.kanban.backend.entity.Card;
import com.kanban.backend.entity.User;
import com.kanban.backend.repository.BoardColumnRepository;
import com.kanban.backend.repository.CardRepository;
import com.kanban.backend.repository.UserRepository;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.server.ResponseStatusException;

import java.util.ArrayList;
import java.util.List;
import java.util.Objects;

/**
 * Card actions. Each one changes the cards table AND writes one row to the card_ledger
 * ledger (tamper-evident history), in the same transaction.
 */
@Service
public class CardService {

    private final CardRepository cards;
    private final BoardColumnRepository columns;
    private final UserRepository users;
    private final BoardService boardService;
    private final LedgerService ledger;

    public CardService(CardRepository cards, BoardColumnRepository columns, UserRepository users,
                       BoardService boardService, LedgerService ledger) {
        this.cards = cards;
        this.columns = columns;
        this.users = users;
        this.boardService = boardService;
        this.ledger = ledger;
    }

    @Transactional
    public CardDto create(Long boardId, CardCreateRequest request, String username) {
        Board board = boardService.requireOwnedBoard(boardId, username);
        BoardColumn column = requireColumnOfBoard(request.columnId(), board);
        User assignee = request.assigneeId() == null ? null : requireUser(request.assigneeId());

        Card card = new Card();
        card.setColumn(column);
        card.setTitle(request.title().trim());
        card.setDescription(request.description());
        card.setAssignee(assignee);
        card.setSortOrder(cards.findByColumnIdOrderBySortOrder(column.getId()).size() + 1); // add at the bottom
        cards.save(card);

        ledger.record(card.getId(), board.getId(), "CREATE", username, LedgerService.json(
                "title", card.getTitle(),
                "column", column.getName(),
                "assignee", assignee == null ? null : assignee.getUsername()));
        return BoardService.toDto(card);
    }

    @Transactional
    public CardDto update(Long cardId, CardUpdateRequest request, String username) {
        Card card = requireOwnedCard(cardId, username);
        String oldTitle = card.getTitle();
        String newTitle = request.title().trim();
        boolean titleChanged = !oldTitle.equals(newTitle);
        boolean descriptionChanged = !Objects.equals(card.getDescription(), request.description());
        if (!titleChanged && !descriptionChanged) {
            return BoardService.toDto(card); // nothing changed, nothing to log
        }

        card.setTitle(newTitle);
        card.setDescription(request.description());
        cards.saveAndFlush(card);

        ledger.record(card.getId(), boardIdOf(card), "UPDATE", username, LedgerService.json(
                "title", newTitle,
                "oldTitle", titleChanged ? oldTitle : null,
                "descriptionChanged", descriptionChanged));
        return BoardService.toDto(card);
    }

    /** Drag and drop: put the card in a column at a position, then renumber both columns. */
    @Transactional
    public CardDto move(Long cardId, CardMoveRequest request, String username) {
        Card card = requireOwnedCard(cardId, username);
        BoardColumn from = card.getColumn();
        BoardColumn to = requireColumnOfBoard(request.columnId(), from.getBoard());

        List<Card> source = new ArrayList<>(cards.findByColumnIdOrderBySortOrder(from.getId()));
        source.removeIf(c -> c.getId().equals(card.getId()));
        List<Card> target = from.getId().equals(to.getId())
                ? source
                : new ArrayList<>(cards.findByColumnIdOrderBySortOrder(to.getId()));

        int position = Math.max(0, Math.min(request.position(), target.size()));
        target.add(position, card);
        card.setColumn(to);

        renumber(source);
        if (target != source) renumber(target);
        cards.flush(); // write the new positions now, so updatedAt is fresh in the answer

        ledger.record(card.getId(), boardIdOf(card), "MOVE", username, LedgerService.json(
                "title", card.getTitle(),
                "from", from.getName(),
                "to", to.getName(),
                "position", position));
        return BoardService.toDto(card);
    }

    @Transactional
    public CardDto assign(Long cardId, CardAssignRequest request, String username) {
        Card card = requireOwnedCard(cardId, username);
        User oldAssignee = card.getAssignee();
        User newAssignee = request.assigneeId() == null ? null : requireUser(request.assigneeId());
        Long oldId = oldAssignee == null ? null : oldAssignee.getId();
        Long newId = newAssignee == null ? null : newAssignee.getId();
        if (Objects.equals(oldId, newId)) {
            return BoardService.toDto(card);
        }

        card.setAssignee(newAssignee);
        cards.saveAndFlush(card);

        ledger.record(card.getId(), boardIdOf(card), "ASSIGN", username, LedgerService.json(
                "title", card.getTitle(),
                "from", oldAssignee == null ? null : oldAssignee.getUsername(),
                "to", newAssignee == null ? null : newAssignee.getUsername()));
        return BoardService.toDto(card);
    }

    /** The card row is deleted, but its history stays in the ledger forever. */
    @Transactional
    public void delete(Long cardId, String username) {
        Card card = requireOwnedCard(cardId, username);
        BoardColumn column = card.getColumn();
        Long boardId = boardIdOf(card);

        ledger.record(card.getId(), boardId, "DELETE", username, LedgerService.json(
                "title", card.getTitle(),
                "column", column.getName()));
        cards.delete(card);

        List<Card> remaining = new ArrayList<>(cards.findByColumnIdOrderBySortOrder(column.getId()));
        remaining.removeIf(c -> c.getId().equals(cardId));
        renumber(remaining);
    }

    /** History popup. Works for deleted cards too, using the board id stored in the ledger. */
    @Transactional(readOnly = true)
    public List<LedgerEntryDto> history(Long cardId, String username) {
        Long boardId = cards.findById(cardId)
                .map(this::boardIdOf)
                .or(() -> ledger.boardIdOfCard(cardId))
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "Card not found"));
        boardService.requireOwnedBoard(boardId, username);
        return ledger.historyOfCard(cardId);
    }

    private Card requireOwnedCard(Long cardId, String username) {
        Card card = cards.findWithDetailsById(cardId)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "Card not found"));
        boardService.requireOwnedBoard(boardIdOf(card), username);
        return card;
    }

    private BoardColumn requireColumnOfBoard(Long columnId, Board board) {
        BoardColumn column = columns.findById(columnId)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "Column not found"));
        if (!column.getBoard().getId().equals(board.getId())) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Column is not in this board");
        }
        return column;
    }

    private User requireUser(Long userId) {
        return users.findById(userId)
                .orElseThrow(() -> new ResponseStatusException(HttpStatus.NOT_FOUND, "User not found"));
    }

    private Long boardIdOf(Card card) {
        return card.getColumn().getBoard().getId();
    }

    private static void renumber(List<Card> list) {
        for (int i = 0; i < list.size(); i++) {
            list.get(i).setSortOrder(i + 1);
        }
    }
}
