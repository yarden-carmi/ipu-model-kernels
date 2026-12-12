{# Input 0's view visits backing offset b + d0*(y + d1*x).
   Keep a row/lane cursor in the padded backing layout; only reload when
   the cursor crosses the valid part of a row. Input 1 follows the store. #}
{% if in0_d0 <= in0_d2 %}
{% set stride = ((in0_d1 + 255) // 256) * in0_d0 * 2 %}
{% macro packed_row(mask, count, label) %}
    SET LR4 CR0 ; LD.MULT R1 LR5 {{ cr.in1 }} ;;
    DEC LR4 1 ;;
{{ label }}_gather:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    INC LR4 1 ; MULT.EE LR9 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ;;
    INC LR2 {{ in0_d0 }} ; INC LR1 {{ stride * in0_d0 }} ;;
    BLT.S LR2 {{ cr.last_chunk }} {{ label }}_advanced ;;
    SUB LR2 LR2 {{ cr.last_chunk }} ; SUB LR1 LR1 LR12 ; INC LR9 {{ in0_d0 }} ;;
    BLT.S LR9 LR7 {{ label }}_lane_ready ;;
    DEC LR9 128 ; INC LR1 1 ;;
{{ label }}_lane_ready:
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.last_width }} {{ label }}_advanced ;;
    SET LR10 CR0 ; {% if (in0_d0 * in0_d1) % 128 == 0 %}INC LR9 1{% else %}DEC LR9 {{ (in0_d0 * in0_d1) % 128 - 1 }}{% endif %} {% if (in0_d0 * in0_d1) // 128 > 0 %}; DEC LR1 {{ (in0_d0 * in0_d1) // 128 }}{% endif %} ;;
{{ label }}_advanced:
    BLE.S LR4 {{ count }} {{ label }}_gather ;;
    MULT.VE LR7 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
{% endmacro %}
    INC LR7 128 ;;
packed_batch:
    SET LR1 LR3 ; SET LR2 LR8 ; SET LR9 CR0 ;;
    SET LR10 CR0 ; SET LR6 CR0 ;;
packed_column:
{% if out0_d1 > 128 %}
    SET LR11 CR0 ;;
packed_full:
    {{ packed_row(cr.full ~ '.L', 'LR13', 'packed_full') }}
    INC LR11 1 ; BLT.S LR11 LR15 packed_full ;;
{% endif %}
    {{ packed_row(cr.tail ~ '.L', 'LR14', 'packed_tail') }}
    INC LR6 1 ; BLT.S LR6 {{ cr.column_limit }} packed_column ;;
    INC LR3 {{ stride }} ; INC LR8 1 ; BLT.S LR8 {{ cr.batch_limit }} packed_batch ;;
    HALT ;;
{% else %}
{% macro add_row(mask, count, label) %}
    SET LR4 CR0 ; LD.MULT R1 LR5 {{ cr.in1 }} ;;
    DEC LR4 1 ; B {{ label }}_check ;;
{{ label }}_cross:
    SUB LR2 LR2 LR9 ; INC LR1 {{ ((in0_d1 + 255) // 256) * in0_d0 * 2 }} ; INC LR10 1 ;;
    SET LR9 LR12 ; BLT.S LR10 {{ cr.last_chunk }} {{ label }}_check ;;
    SET LR9 {{ cr.last_width }} ; BEQ LR10 {{ cr.last_chunk }} {{ label }}_check ;;
    SET LR10 CR0 ; SET LR9 LR12 ; B {{ label }}_check ;;
{{ label }}_check:
    BGE.S LR2 LR9 {{ label }}_cross ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; SUB LR8 LR9 {{ cr.step }} ;;
{{ label }}_gather:
    INC LR4 1 ; MULT.EE LR2 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; BGE.S LR4 {{ count }} {{ label }}_add ;;
    ADD LR2 LR2 {{ cr.step }} ; BLT.S LR2 LR8 {{ label }}_gather ;;
    B {{ label }}_cross ;;
{{ label }}_add:
    MULT.VE LR7 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; ADD LR2 LR2 {{ cr.step }} ;;
    INC LR5 1 ;;
{% endmacro %}

    INC LR7 128 ; INC LR12 128 ;;
batch:
    SET LR1 CR0 ; SET LR2 LR3 ; SET LR10 CR0 ;;
    SET LR9 {% if in0_d2 <= 128 %}{{ cr.last_width }}{% else %}LR12{% endif %} ; SET LR6 CR0 ;;
column:
{% if out0_d1 > 128 %}
    SET LR11 CR0 ;;
full_row:
    {{ add_row(cr.full ~ '.L', 'LR13', 'full') }}
    INC LR11 1 ; BLT.S LR11 LR15 full_row ;;
{% endif %}
    {{ add_row(cr.tail ~ '.L', 'LR14', 'tail') }}
    INC LR6 1 ; BLT.S LR6 {{ cr.column_limit }} column ;;
    INC LR3 1 ; BLT.S LR3 {{ cr.batch_limit }} batch ;;
    HALT ;;
{% endif %}
