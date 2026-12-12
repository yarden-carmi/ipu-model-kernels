{# The strided view advances the flat in0 offset by the view height per
   column. in1 advances by a column's worth of padded batch vectors.
   Each pick advances the accumulator lane so both products use the same
   destination; only the next in0 address needs the lane-wrap correction. #}
{% macro pick(advance=false, label='') %}
    MULT.EE LR2 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.ones }}.L ; LD.MULT R0 LR4 {{ cr.in1 }} ; INC LR3 1{% if advance %} ; ADD LR1 LR1 {{ cr.step0 }}.L{% if out0_d1 % 128 %} ; BLT.S LR2 {{ cr.full }}.H {{ label }}{% endif %}{% endif %} ;;
{% if advance and out0_d1 % 128 %}
    DEC LR2 128 ; INC LR1 1 ;;
{{ label }}:
{% endif %}
{% endmacro %}
{% macro add() %}
    MULT.EE LR5 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR3 {{ cr.ones }}.L
{% endmacro %}
{% macro gather(count, label, ds, limit, more=false) %}
    SET LR3 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    DEC LR3 1 ;;
{% if count > 1 %}
{{ label }}:
    {{ pick(true, label ~ '_add') }}
    {{ add() }} ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR3 {{ limit }}.H {{ label }} ; ADD LR2 LR2 {{ cr.step0 }}.H ; ADD LR4 LR4 {{ cr.step1 }} ;;
{% endif %}
    {{ pick(more, label ~ '_last_add') }}
    {{ add() }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ;;
    INC LR11 1 {% if more %}; ADD LR2 LR2 {{ cr.step0 }}.H ; ADD LR4 LR4 {{ cr.step1 }}{% endif %} ;;
{% endmacro %}

batch:
    SET LR7 LR12 ; SET LR8 CR0 ; SET LR9 LR13 ;;
    SET LR6 CR0 ;;
row:
    SET LR1 LR7 ; SET LR2 LR8 ; SET LR4 LR9 ;;
{% if out0_d2 > 128 %}
    SET LR10 CR0 ;;
block:
    {{ gather(128, 'gather_full', cr.full, cr.ones, true) }}
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.blocks }}.L block ;;
{% endif %}
    {{ gather(1 + (out0_d2 - 1) % 128, 'gather_tail', cr.tail, cr.tail) }}
    BLT.S LR6 {{ cr.row_batch }}.L next_row ; INC LR6 1 ;;
{% if out0_d0 > 1 %}
    BLT.S LR14 {{ cr.row_batch }}.H next_batch ; INC LR14 1 ;;
{% endif %}
    HALT ;;
next_row:
    INC LR8 1 ; ADD LR9 LR9 LR15 ;;
    BNE LR8 {{ cr.blocks }}.H row ;;
    SET LR8 CR0 ; INC LR7 1 ; BEQ CR0 CR0 row ;;
{% if out0_d0 > 1 %}
next_batch:
    ADD LR12 LR12 {{ cr.batch0 }} ; INC LR5 1 ;;
    BNE LR5 {{ cr.blocks }}.H batch ;;
    SET LR5 CR0 ; INC LR13 1 ; BEQ CR0 CR0 batch ;;
{% endif %}
