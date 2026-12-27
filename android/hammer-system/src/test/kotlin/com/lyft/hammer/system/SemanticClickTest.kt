package com.lyft.hammer.system

import com.lyft.hammer.agent.AgentError
import com.lyft.hammer.agent.AgentErrorCode
import org.assertj.core.api.Assertions.assertThat
import org.assertj.core.api.Assertions.assertThatThrownBy
import org.junit.Test

class SemanticClickTest {

    private class FakeNode(
        override val resourceId: String? = null,
        override val text: String? = null,
        override val contentDescription: String? = null,
        override val bounds: Bounds = Bounds(0, 0, 1000, 1000),
        override val isVisible: Boolean = true,
        override val isClickable: Boolean = false,
        override val isEnabled: Boolean = true,
        override val children: List<ClickableNode> = emptyList(),
        private val accepts: Boolean = true,
    ) : ClickableNode {
        var clicks = 0

        override fun click(): Boolean {
            clicks++
            return accepts
        }
    }

    private val link = FakeNode(text = "terms", bounds = Bounds(500, 0, 700, 100))
    private val row = FakeNode(
        resourceId = "bff_terms_checkbox_0",
        contentDescription = "I agree",
        bounds = Bounds(0, 0, 1000, 100),
        isClickable = true,
        children = listOf(link),
    )
    private val screen = FakeNode(children = listOf(row))

    private fun id(value: String) = ClickTarget(identifier = value, label = null, point = null)

    @Test
    fun click_identifier_clicksTheNodeNotTheLinkInsideIt() {
        SemanticClick.click(listOf(screen), id("bff_terms_checkbox_0"))

        assertThat(row.clicks).isEqualTo(1)
        assertThat(link.clicks).isEqualTo(0)
    }

    @Test
    fun click_identifierWithPackagePrefix_matches() {
        val prefixed = FakeNode(resourceId = "com.app:id/switch", isClickable = true)

        SemanticClick.click(listOf(FakeNode(children = listOf(prefixed))), id("switch"))

        assertThat(prefixed.clicks).isEqualTo(1)
    }

    @Test
    fun click_label_matchesContentDescriptionOrText() {
        SemanticClick.click(listOf(screen), ClickTarget(null, "I agree", null))

        assertThat(row.clicks).isEqualTo(1)
    }

    @Test
    fun click_point_clicksTheClickableAncestorOfTheDeepestNode() {
        SemanticClick.click(listOf(screen), ClickTarget(null, null, Point(600.0, 50.0)))

        assertThat(row.clicks).isEqualTo(1)
        assertThat(link.clicks).isEqualTo(0)
    }

    @Test
    fun click_pointOutsideEveryNode_isNotFound() {
        val small = FakeNode(bounds = Bounds(0, 0, 10, 10))

        assertThatThrownBy { SemanticClick.click(listOf(small), ClickTarget(null, null, Point(50.0, 50.0))) }
            .isInstanceOfSatisfying(AgentError::class.java) { assertThat(it.code).isEqualTo(AgentErrorCode.NOT_FOUND) }
    }

    @Test
    fun click_missingElement_isNotFound() {
        assertThatThrownBy { SemanticClick.click(listOf(screen), id("nope")) }
            .isInstanceOfSatisfying(AgentError::class.java) {
                assertThat(it.code).isEqualTo(AgentErrorCode.NOT_FOUND)
                assertThat(it.message).contains("identifier \"nope\"")
            }
    }

    @Test
    fun click_invisibleElement_isNotFound() {
        val hidden = FakeNode(resourceId = "x", isClickable = true, isVisible = false)

        assertThatThrownBy { SemanticClick.click(listOf(hidden), id("x")) }
            .isInstanceOfSatisfying(AgentError::class.java) { assertThat(it.code).isEqualTo(AgentErrorCode.NOT_FOUND) }
        assertThat(hidden.clicks).isEqualTo(0)
    }

    @Test
    fun click_elementThatIsNotClickable_failsWithoutClickingItsParent() {
        val parent = FakeNode(isClickable = true, children = listOf(FakeNode(resourceId = "label")))

        assertThatThrownBy { SemanticClick.click(listOf(parent), id("label")) }
            .isInstanceOfSatisfying(AgentError::class.java) {
                assertThat(it.code).isEqualTo(AgentErrorCode.INVALID_ARGUMENTS)
                assertThat(it.message).contains("isn't clickable")
            }
        assertThat(parent.clicks).isEqualTo(0)
    }

    @Test
    fun click_disabledElement_fails() {
        val disabled = FakeNode(resourceId = "x", isClickable = true, isEnabled = false)

        assertThatThrownBy { SemanticClick.click(listOf(disabled), id("x")) }
            .hasMessageContaining("disabled")
        assertThat(disabled.clicks).isEqualTo(0)
    }

    @Test
    fun click_twoMatches_isAmbiguous() {
        val first = FakeNode(contentDescription = "OK", isClickable = true)
        val second = FakeNode(contentDescription = "OK", isClickable = true)

        assertThatThrownBy { SemanticClick.click(listOf(FakeNode(children = listOf(first, second))), ClickTarget(null, "OK", null)) }
            .isInstanceOfSatisfying(AgentError::class.java) { assertThat(it.code).isEqualTo(AgentErrorCode.AMBIGUOUS_TARGET) }
        assertThat(first.clicks + second.clicks).isEqualTo(0)
    }

    @Test
    fun click_refusedByTheNode_fails() {
        val stubborn = FakeNode(resourceId = "x", isClickable = true, accepts = false)

        assertThatThrownBy { SemanticClick.click(listOf(stubborn), id("x")) }
            .isInstanceOfSatisfying(AgentError::class.java) { assertThat(it.code).isEqualTo(AgentErrorCode.FAILED) }
    }
}
