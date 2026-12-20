package com.kanban.backend.controller;

import com.kanban.backend.dto.*;
import com.kanban.backend.service.CardService;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.*;

import java.util.List;

/** Card routes: edit, move, assign, delete, history. */
@RestController
@RequestMapping("/api/cards")
public class CardController {

    private final CardService cardService;

    public CardController(CardService cardService) {
        this.cardService = cardService;
    }

    @PutMapping("/{cardId}")
    public CardDto update(@PathVariable Long cardId, @Valid @RequestBody CardUpdateRequest request,
                          Authentication auth) {
        return cardService.update(cardId, request, auth.getName());
    }

    @PutMapping("/{cardId}/move")
    public CardDto move(@PathVariable Long cardId, @Valid @RequestBody CardMoveRequest request,
                        Authentication auth) {
        return cardService.move(cardId, request, auth.getName());
    }

    @PutMapping("/{cardId}/assign")
    public CardDto assign(@PathVariable Long cardId, @RequestBody CardAssignRequest request,
                          Authentication auth) {
        return cardService.assign(cardId, request, auth.getName());
    }

    @DeleteMapping("/{cardId}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void delete(@PathVariable Long cardId, Authentication auth) {
        cardService.delete(cardId, auth.getName());
    }

    @GetMapping("/{cardId}/history")
    public List<LedgerEntryDto> history(@PathVariable Long cardId, Authentication auth) {
        return cardService.history(cardId, auth.getName());
    }
}
