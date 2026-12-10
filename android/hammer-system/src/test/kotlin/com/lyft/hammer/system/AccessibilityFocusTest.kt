package com.lyft.hammer.system

import com.lyft.hammer.agent.AgentError
import com.lyft.hammer.agent.AgentErrorCode
import org.assertj.core.api.Assertions.assertThat
import org.assertj.core.api.Assertions.assertThatThrownBy
import org.junit.Test

class AccessibilityFocusTest {

    private class FakeNode(
        override val bounds: Bounds,
        override val label: String? = null,
        override val isVisible: Boolean = true,
        override val isFocusable: Boolean = label != null,
        override val children: List<FocusNode> = emptyList(),
    ) : FocusNode {
        var focused = false

        override fun focus(): Boolean {
            focused = true
            return true
        }
    }

    private val screen = Bounds(0, 0, 1000, 2000)

    @Test
    fun theSmallestFocusableNodeAtThePointGetsTheFocus() {
        val icon = FakeNode(Bounds(10, 10, 90, 90))
        val button = FakeNode(Bounds(0, 0, 100, 100), label = "Open menu", children = listOf(icon))
        val card = FakeNode(Bounds(0, 0, 500, 500), label = "Card", children = listOf(button))

        val result = AccessibilityFocus.focus(listOf(FakeNode(screen, children = listOf(card))), Point(50.0, 50.0), null)

        assertThat(result).isEqualTo(FocusResult("Open menu", focused = true))
        assertThat(button.focused).isTrue()
        assertThat(card.focused).isFalse()
    }

    @Test
    fun aLabelPicksItsNodeOverASmallerOne() {
        val badge = FakeNode(Bounds(40, 40, 60, 60), label = "3")
        val button = FakeNode(Bounds(0, 0, 100, 100), label = "Inbox", children = listOf(badge))

        val result = AccessibilityFocus.focus(listOf(FakeNode(screen, children = listOf(button))), Point(50.0, 50.0), "Inbox")

        assertThat(result.label).isEqualTo("Inbox")
        assertThat(badge.focused).isFalse()
    }

    @Test
    fun theFrontWindowAtThePointWins() {
        val dialogButton = FakeNode(Bounds(0, 0, 100, 100), label = "Allow")
        val appButton = FakeNode(Bounds(0, 0, 100, 100), label = "Open menu")
        val windows = listOf(
            FakeNode(Bounds(0, 0, 500, 500), children = listOf(dialogButton)),
            FakeNode(screen, children = listOf(appButton)),
        )

        assertThat(AccessibilityFocus.focus(windows, Point(50.0, 50.0), "Open menu").label).isEqualTo("Allow")
        assertThat(appButton.focused).isFalse()
    }

    @Test
    fun hiddenNodesAreSkipped() {
        val hidden = FakeNode(Bounds(0, 0, 100, 100), label = "Hidden", isVisible = false)
        val window = FakeNode(screen, children = listOf(hidden))

        assertThatThrownBy { AccessibilityFocus.focus(listOf(window), Point(50.0, 50.0), null) }
            .isInstanceOf(AgentError::class.java)
            .extracting { (it as AgentError).code }
            .isEqualTo(AgentErrorCode.NOT_FOUND)
    }

    @Test
    fun aPointOutsideEveryWindowIsNotFound() {
        assertThatThrownBy { AccessibilityFocus.focus(listOf(FakeNode(screen)), Point(-1.0, 5.0), null) }
            .isInstanceOf(AgentError::class.java)
    }
}
