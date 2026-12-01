package com.lyft.hammer.agent.ui

import org.assertj.core.api.Assertions.assertThat
import org.junit.Test

class TextBesideDescriptionTest {

    @Test
    fun textIsTheValueWhenTheDescriptionIsTheLabel() {
        assertThat(textBesideDescription(listOf("Due date:"), listOf("Mar 3"))).isEqualTo("Mar 3")
    }

    @Test
    fun textIsTheLabelWithoutADescription() {
        assertThat(textBesideDescription(null, listOf("Mar 3"))).isNull()
    }

    @Test
    fun blankDescriptionsDoNotCount() {
        assertThat(textBesideDescription(listOf(" "), listOf("Mar 3"))).isNull()
    }

    @Test
    fun noTextHasNoValue() {
        assertThat(textBesideDescription(listOf("Due date:"), null)).isNull()
        assertThat(textBesideDescription(listOf("Due date:"), listOf(""))).isNull()
    }

    @Test
    fun mergedTextsAreJoined() {
        assertThat(textBesideDescription(listOf("Due"), listOf("Mar 3", "5:00 PM"))).isEqualTo("Mar 3 5:00 PM")
    }

    @Test
    fun textThatRepeatsTheLabelIsNotAValue() {
        assertThat(textBesideDescription(listOf("Settings"), listOf("Settings"))).isNull()
    }
}
