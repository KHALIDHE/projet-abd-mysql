package com.kanban.backend.controller;

import com.kanban.backend.dto.VerifyResultDto;
import com.kanban.backend.service.LedgerService;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/** The "Verify" button: runs the stored procedure verify_card_ledger on the whole history. */
@RestController
@RequestMapping("/api/ledger")
public class LedgerController {

    private final LedgerService ledger;

    public LedgerController(LedgerService ledger) {
        this.ledger = ledger;
    }

    /** GET /api/ledger/verify = quick check (new rows only), GET /api/ledger/verify?full=true = every row. */
    @GetMapping("/verify")
    public VerifyResultDto verify(@RequestParam(defaultValue = "false") boolean full) {
        return ledger.verify(full);
    }
}
