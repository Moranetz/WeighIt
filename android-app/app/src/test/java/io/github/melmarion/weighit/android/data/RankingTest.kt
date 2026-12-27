package io.github.moranetz.weighit.android.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class RankingTest {
    private val evidence = (1..4).map { EvidenceEntity(id = "e$it", boardId = "b", text = "fact $it", sortOrder = it) }

    /** Each idea is a name and one rating per fact; null means nobody has rated it. */
    private fun board(vararg ideas: Pair<String, List<Rating?>>, ruledOut: Set<String> = emptySet()) = BoardSnapshot(
        board = BoardEntity(id = "b"),
        hypotheses = ideas.mapIndexed { i, idea ->
            HypothesisEntity(id = idea.first, boardId = "b", name = idea.first, sortOrder = i, isRuledOut = idea.first in ruledOut)
        },
        evidence = evidence,
        cellRatings = ideas.flatMap { (name, ratings) ->
            ratings.mapIndexed { i, r ->
                CellRatingEntity(boardId = "b", evidenceId = evidence[i].id, hypothesisId = name, ratingValue = r?.rawValue)
            }
        }
    )

    private val yes = Rating.SUPPORTS
    private val strongYes = Rating.STRONGLY_SUPPORTS
    private val no = Rating.CONTRADICTS

    @Test
    fun fewestContradictionsBeatsTheHigherScore() {
        val b = board("popular" to listOf(strongYes, strongYes, strongYes, no), "steady" to listOf(yes, null, yes, Rating.IRRELEVANT))
        assertEquals(listOf("steady", "popular"), b.rankedHypotheses.map { it.hypothesis.id })
        assertEquals("steady", b.confirmedLeader?.id)
        assertEquals(1, b.stillTied.size)
    }

    @Test
    fun anUncheckedIdeaIsNeverTheLeader() {
        val b = board("checked" to listOf(yes, yes, yes, no), "blank" to listOf(null, null, null, null))
        assertEquals("blank", b.rankedHypotheses.first().hypothesis.id)
        assertNull(b.confirmedLeader)
        assertEquals("blank", b.checkNext?.id)
    }

    @Test
    fun halfTheEvidenceIsEnoughAndLessIsNot() {
        assertNull(board("a" to listOf(yes, null, null, null)).confirmedLeader)
        assertEquals("a", board("a" to listOf(yes, yes, null, null)).confirmedLeader?.id)
    }

    @Test
    fun equalContradictionsAreATie() {
        val b = board("a" to listOf(yes, yes, yes, no), "b" to listOf(no, yes, null, null))
        assertEquals(listOf("a", "b"), b.stillTied.map { it.id })
    }

    @Test
    fun ruledOutIdeasAndEmptyBoardsAreSafe() {
        val b = board("a" to listOf(yes, yes, yes, yes), "b" to listOf(no, no, no, no), ruledOut = setOf("a"))
        assertEquals(listOf("b"), b.rankedHypotheses.map { it.hypothesis.id })
        val empty = board()
        assertNull(empty.confirmedLeader)
        assertNull(empty.checkNext)
        assertEquals(0, empty.stillTied.size)
    }
}
