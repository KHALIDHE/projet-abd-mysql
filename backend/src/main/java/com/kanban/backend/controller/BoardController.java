package com.kanban.backend.controller;

import com.kanban.backend.dto.*;
import com.kanban.backend.service.BoardService;
import com.kanban.backend.service.CardService;
import com.kanban.backend.service.LedgerService;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.*;

import java.util.List;

/** Board routes. auth.getName() = the username inside the JWT token. */
@RestController
@RequestMapping("/api/boards")
public class BoardController {

    private final BoardService boardService;
    private final CardService cardService;
    private final LedgerService ledger;

    public BoardController(BoardService boardService, CardService cardService, LedgerService ledger) {
        this.boardService = boardService;
        this.cardService = cardService;
        this.ledger = ledger;
    }

    @GetMapping
    public List<BoardSummaryDto> myBoards(Authentication auth) {
        return boardService.listMine(auth.getName());
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public BoardSummaryDto create(@Valid @RequestBody BoardRequest request, Authentication auth) {
        return boardService.create(request, auth.getName());
    }

    @GetMapping("/{boardId}")
    public BoardDetailDto get(@PathVariable Long boardId, Authentication auth) {
        return boardService.getDetail(boardId, auth.getName());
    }

    @DeleteMapping("/{boardId}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void delete(@PathVariable Long boardId, Authentication auth) {
        boardService.delete(boardId, auth.getName());
    }

    @PostMapping("/{boardId}/cards")
    @ResponseStatus(HttpStatus.CREATED)
    public CardDto createCard(@PathVariable Long boardId, @Valid @RequestBody CardCreateRequest request,
                              Authentication auth) {
        return cardService.create(boardId, request, auth.getName());
    }

    @GetMapping("/{boardId}/history")
    public List<LedgerEntryDto> history(@PathVariable Long boardId, Authentication auth) {
        boardService.requireOwnedBoard(boardId, auth.getName());
        return ledger.historyOfBoard(boardId);
    }
}
