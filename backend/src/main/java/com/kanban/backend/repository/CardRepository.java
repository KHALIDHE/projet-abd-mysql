package com.kanban.backend.repository;

import com.kanban.backend.entity.Card;
import org.springframework.data.jpa.repository.EntityGraph;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.List;
import java.util.Optional;

public interface CardRepository extends JpaRepository<Card, Long> {

    /**
     * All cards of a board, in order, WITH their assignee in the same query.
     * Without @EntityGraph, Hibernate would run one extra query per card (the "N+1 problem").
     */
    @EntityGraph(attributePaths = "assignee")
    List<Card> findByColumnBoardIdOrderBySortOrder(Long boardId);

    List<Card> findByColumnIdOrderBySortOrder(Long columnId);

    /** One card with its column, board, board owner and assignee: everything an action needs, in ONE query. */
    @EntityGraph(attributePaths = {"column", "column.board", "column.board.owner", "assignee"})
    Optional<Card> findWithDetailsById(Long id);
}
