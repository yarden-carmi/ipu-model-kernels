{# Gather the strided view into the accumulator, then add the whole in1 row.
   For flat source index f, LR2 is f % in0_d2, LR4 is (f // in0_d2) % 128,
   and LR1 is the physical row. Adjacent output columns advance f by the
   view height, which can differ from the stored height on a tile. #}
{% macro pick() %}
    MULT.EE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.ones }}.L
{% endmacro %}
{% macro advance(label, final=false) %}
    {{ pick() }} ; BLT.S LR2 {{ cr.width }}.L {{ label }}_lane ; ADD LR2 LR2 {{ cr.step0 }}.L ; ADD LR1 LR1 LR8 ;;
    SUB LR1 LR1 {{ cr.batch0 }} ; INC LR4 1 ; SUB LR2 LR2 {{ cr.width }}.H ;;
{{ label }}_lane:
    BLT.S LR4 {{ cr.limits }}.H {{ label }}_load ; ADD LR4 LR4 {{ cr.step0 }}.H {% if final %}; LD.MULT R0 LR14 {{ cr.in1 }}{% endif %} ;;
    DEC LR4 128 ; INC LR1 1 ;;
{% endmacro %}
{% macro gather(count, label, mask, more) %}
    SET LR3 CR0 ;;
    DEC LR3 1 ;;
{% if count > 1 %}
    SET LR7 CR0 ;;
{% if count > 2 %}    INC LR7 {{ count - 2 }} ;; {% endif %}
    BEQ CR0 CR0 {{ label }}_load ;;
{{ label }}:
    {{ advance(label) }}
{{ label }}_load:
    LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR3 LR7 {{ label }} ; INC LR3 1 ;;
{% else %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR3 1 ;;
{% endif %}
{% if more %}
    {{ advance(label ~ '_next', true) }}
{{ label }}_next_load:
{% else %}
    {{ pick() }} ; LD.MULT R0 LR14 {{ cr.in1 }} ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR5 CR0 ; SET LR10 CR0 ;;
    SET LR14 CR0 ;;
    DEC LR14 1 ;;
    SET LR6 CR0 ;;
batch:
    SET LR11 LR10 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    SET LR15 CR0 ;;
row:
    SET LR1 LR11 ; SET LR2 LR12 ; SET LR4 LR13 ;;
{% if out0_d2 >= 128 %}
    SET LR5 CR0 ;;
block:
    INC LR14 1 ; BLT.S LR5 {{ cr.limits }}.L full_more ;;
    {{ gather(128, 'gather_full', cr.full, out0_d2 % 128 != 0) }}
    BEQ CR0 CR0 after_full ;;
{% if out0_d2 >= 256 %}
full_more:
    {{ gather(128, 'gather_next', cr.full, true) }}
    INC LR5 1 ; BEQ CR0 CR0 block ;;
{% else %}
full_more:
    HALT ;;
{% endif %}
after_full:
{% endif %}
{% if out0_d2 % 128 %}
    INC LR14 1 ;;
    {{ gather(out0_d2 % 128, 'gather_tail', cr.tail, false) }}
{% endif %}
    BLT.S LR15 {{ cr.row_batch }}.L next_row ; INC LR15 1 ; INC LR12 1 ;;
{% if out0_d0 > 1 %}
    BLT.S LR6 {{ cr.row_batch }}.H next_batch ; INC LR6 1 ; ADD LR10 LR10 {{ cr.batch0 }} ;;
{% endif %}
    HALT ;;
{% if out0_d0 > 1 %}
next_batch:
    BEQ CR0 CR0 batch ;;
{% endif %}
next_row:
    BLT.S LR12 {{ cr.width }}.H row_col_ready ;;
    SUB LR11 LR11 {{ cr.batch0 }} ; SET LR12 CR0 ; SET LR7 CR0 ;;
    INC LR13 1 ; INC LR7 128 ;;
    BLT.S LR13 LR7 row_col_ready ;;
    SET LR13 CR0 ; INC LR11 1 ; BEQ CR0 CR0 row_col_ready ;;
row_col_ready:
    ADD LR11 LR11 LR9 ; BEQ CR0 CR0 row ;;
