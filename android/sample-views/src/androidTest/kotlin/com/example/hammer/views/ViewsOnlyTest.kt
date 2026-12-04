package com.example.hammer.views

import androidx.test.core.app.ActivityScenario
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.lyft.hammer.agent.testing.AgentClient
import com.lyft.hammer.agent.testing.arguments
import org.assertj.core.api.Assertions.assertThat
import org.junit.After
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class ViewsOnlyTest {

    private val agent = AgentClient("com.example.hammer.views")
    private lateinit var scenario: ActivityScenario<MainActivity>

    @Before
    fun launch() {
        scenario = ActivityScenario.launch(MainActivity::class.java)
        agent.runOk("wait_for", arguments("identifier" to "greet_button", "timeout" to 10))
    }

    @After
    fun close() {
        scenario.close()
    }

    @Test
    fun composeUi_isNotOnTheClasspath() {
        assertThat(runCatching { Class.forName("androidx.compose.ui.node.RootForTest") }.exceptionOrNull())
            .isInstanceOf(ClassNotFoundException::class.java)
    }

    @Test
    fun describe_listsTheViews() {
        val button = agent.element { it.optString("identifier") == "greet_button" }

        assertThat(button?.getString("label")).isEqualTo("Greet")
        assertThat(button?.getBoolean("hittable")).isTrue()
    }

    @Test
    fun describe_blankContentDescription_labelsTheTextViewWithItsText() {
        val note = agent.element { it.optString("identifier") == "note" }

        assertThat(note?.optString("label")).isEqualTo("Greetings are not saved")
    }

    @Test
    fun typeTextThenTap_greetsTheName() {
        agent.runOk("type_text", arguments("identifier" to "name_field", "text" to "Ada"))
        agent.runOk("tap", arguments("label" to "Greet"))

        agent.runOk("wait_for", arguments("label" to "Hello, Ada", "timeout" to 5))
    }

    @Test
    fun describe_viewWithAnAction_listsItsLabel() {
        greet("Ada")

        val greeting = agent.element { it.optString("identifier") == "greeting" }

        val action = greeting!!.getJSONArray("actions").getJSONObject(0)

        assertThat(action.getString("kind") to action.getString("label")).isEqualTo("custom" to "Clear")
    }

    @Test
    fun performAction_viewAction_runsIt() {
        greet("Ada")

        agent.runOk("perform_action", arguments("identifier" to "greeting", "action" to "Clear"))

        agent.runOk("wait_for", arguments("label" to "Hello, Ada", "condition" to "gone", "timeout" to 5))
    }

    private fun greet(name: String) {
        agent.runOk("type_text", arguments("identifier" to "name_field", "text" to name))
        agent.runOk("tap", arguments("label" to "Greet"))
        agent.runOk("wait_for", arguments("label" to "Hello, $name", "timeout" to 5))
    }
}
