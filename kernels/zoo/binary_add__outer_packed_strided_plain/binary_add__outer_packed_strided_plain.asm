{# Keep the original vector add/store, but form its first operand directly
   in the accumulator from the input view's strided channel picks. #}
{% macro add_row(mask) %}
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; SET LR2 LR15 ;;
{% endmacro %}

{% macro channel(label) %}
    SET LR3 LR8 ; SET LR4 LR9 ; SET LR5 {{ cr.out0_d1 }} ;;
{{ label }}_pixel:
{% if in0_d1 % 128 == 0 %}
    {# Stop at the earlier of the output row boundary and the channel end. #}
    ADD LR12 LR2 LR5 ;;
    BLE.S LR12 LR14 {{ label }}_bound ;;
    SET LR12 LR14 ;;
{{ label }}_bound:
    DEC LR12 2 ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
    BGT.S LR2 LR12 {{ label }}_last ;;
{{ label }}_gather:
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ; DEC LR5 1 ; INC LR3 {{ in0_d1 // 128 }} ; LD.MULT R0 LR3 {{ cr.in0 }} ; BLT.S LR2 LR12 {{ label }}_gather ;;
{{ label }}_last:
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ; DEC LR5 1 ; INC LR3 {{ in0_d1 // 128 }} ;;
{% else %}
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ; DEC LR5 1 ;;
{% endif %}
    BNE LR2 LR14 {{ label }}_partial ;;
    {{ add_row('CR15.L') }}
{{ label }}_partial:
    BEQ LR5 CR0 {{ label }}_end ;;
{% if in0_d1 % 128 and in0_d1 // 128 %}
    INC LR3 {{ in0_d1 // 128 }} ;;
{% endif %}
{% if in0_d1 % 128 %}
    INC LR4 {{ in0_d1 % 128 }} ; BLT.S LR4 LR13 {{ label }}_pixel ;;
    DEC LR4 128 ; INC LR3 1 ;;
{% endif %}
    B {{ label }}_pixel ;;
{{ label }}_end:
    DEC LR6 1 ; INC LR9 1 ; BLT.S LR9 LR14 {{ label }}_next ;;
    SET LR9 CR0 ; INC LR8 1 ;;
{{ label }}_next:
{% endmacro %}

    INC LR13 128 ; INC LR14 127 ; DEC LR15 1 ;;
    SET LR11 {{ cr.out0_d0 }} ; SET LR2 LR15 ;;
batch:
    SET LR8 LR10 ; SET LR9 CR0 ; SET LR6 {{ cr.out0_d2 }} ;;
pair:
    {{ channel('first') }}
{% if out0_d2 % 2 %}
    BEQ LR6 CR0 odd_tail ;;
{% endif %}
    {{ channel('second') }}
{% if (out0_d1 * 2) % 128 %}
    {{ add_row(cr.tail ~ '.L') }}
{% endif %}
    BNZ LR6 pair ;;
{% if out0_d2 % 2 %}
    B next_batch ;;
odd_tail:
{% if out0_d1 % 128 %}
    {{ add_row(cr.odd_tail ~ '.L') }}
{% endif %}
{# The unused second channel can leave whole rows of padding. #}
{% if (2 * out0_d1 + 127) // 128 > (out0_d1 + 127) // 128 %}
    INC LR5 {{ (2 * out0_d1 + 127) // 128 - (out0_d1 + 127) // 128 }} ; DEC LR1 1 ;;
odd_pad:
    MULT.VE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; DEC LR5 1 ; BNE LR5 CR1 odd_pad ;;
    INC LR1 1 ;;
{% endif %}
{% endif %}
next_batch:
    ADD LR10 LR10 {{ cr.input_plane }} ; DEC LR11 1 ; BNE LR11 CR1 batch ;;
    HALT ;;
