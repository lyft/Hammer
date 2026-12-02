package com.lyft.hammer.agent.ui

import org.assertj.core.api.Assertions.assertThat
import org.junit.Test

class ViewValueTest {

    @Test
    fun viewValue_editableText_winsOverEverythingElse() {
        assertThat(viewValue(editableText = "9", stateDescription = "Nine", selectedItem = null, checked = null)).isEqualTo("9")
    }

    @Test
    fun viewValue_stateDescription_isTheValue() {
        assertThat(viewValue(editableText = null, stateDescription = "50 percent", selectedItem = null, checked = null))
            .isEqualTo("50 percent")
    }

    @Test
    fun viewValue_toggleWithStateDescription_isItsCheckedState() {
        assertThat(viewValue(editableText = null, stateDescription = "ON", selectedItem = null, checked = true)).isEqualTo("1")
        assertThat(viewValue(editableText = null, stateDescription = "not checked", selectedItem = null, checked = false))
            .isEqualTo("0")
    }

    @Test
    fun viewValue_spinner_isItsSelectedItem() {
        assertThat(viewValue(editableText = null, stateDescription = null, selectedItem = "PM", checked = null)).isEqualTo("PM")
    }

    @Test
    fun viewValue_toggle_isItsCheckedState() {
        assertThat(viewValue(editableText = null, stateDescription = null, selectedItem = null, checked = true)).isEqualTo("1")
        assertThat(viewValue(editableText = null, stateDescription = "", selectedItem = null, checked = false)).isEqualTo("0")
    }

    @Test
    fun viewValue_plainView_hasNone() {
        assertThat(viewValue(editableText = null, stateDescription = null, selectedItem = null, checked = null)).isNull()
    }
}
