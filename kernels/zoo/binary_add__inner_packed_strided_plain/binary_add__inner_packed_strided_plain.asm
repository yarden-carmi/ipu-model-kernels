{# Gather both operands directly into the same accumulator row.
   Advance in0 by the logical view height, not the stored height: they can
   differ on an HBM tile. Each pair leaves the next addresses ready to load. #}
{% macro pair(ready) %}
    MULT.EE LR2 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.ones }}.L ; LD.MULT R0 LR3 {{ cr.in1 }} ; ADD LR1 LR1 {{ cr.step0 }}.L ;;
    MULT.EE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR5 {{ cr.ones }}.L ; ADD LR2 LR2 {{ cr.step0 }}.H ; INC LR3 {{ (in1_d1 + 127) // 128 }} ; BLT.S LR2 {{ cr.blocks_carry }}.H {{ ready }} ;;
    DEC LR2 128 ; INC LR1 1 ;;
{% endmacro %}
{% macro gather(count, label, mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR5 CR0 ; SET LR7 CR0 ;;
{% if count > 1 %}
    INC LR7 {{ count - 2 }} ;;
{{ label }}:
    {{ pair(label ~ '_advance') }}
{{ label }}_advance:
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR5 1 ; BLT.S LR5 LR7 {{ label }} ;;
{% endif %}
    {{ pair(label ~ '_store') }}
{{ label }}_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ; INC LR14 1 ;;
{% endmacro %}

    SET LR8 {{ cr.step1_skip }}.L ; SET LR0 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    SET LR14 CR0 ;;
    DEC LR14 1 ;;
batch:
    SET LR15 CR0 ; SET LR4 CR0 ;;
row:
    SET LR1 LR11 ; SET LR2 LR12 ; SET LR3 LR13 ;;
{% if out0_d2 >= 128 %}
    SET LR6 CR0 ;;
block:
    {{ gather(128, 'gather_full', cr.full) }}
    INC LR6 1 ; BLT.S LR6 {{ cr.blocks_carry }}.L block ;;
{% endif %}
{% if out0_d2 % 128 %}
    {{ gather(out0_d2 % 128, 'gather_tail', cr.tail) }}
{% endif %}
    INC LR12 1 ; BLT.S LR15 {{ cr.row_batch }}.L next_row ; INC LR15 1 ;;
{% if out0_d0 > 1 %}
    BEQ LR10 {{ cr.row_batch }}.H finish ;;
    INC LR10 1 ; ADD LR11 LR11 {{ cr.skip0_rows }} ; ADD LR12 LR12 {{ cr.step1_skip }}.H ;;
    ADD LR13 LR13 {{ cr.skip1 }} ; BLT.S LR12 LR8 batch ;;
    DEC LR12 128 ; INC LR11 1 ; BEQ CR0 CR0 batch ;;
{% else %}
    HALT ;;
{% endif %}
next_row:
    BLT.S LR12 LR8 row0_ready ;;
    SET LR12 CR0 ; INC LR11 1 ;;
row0_ready:
    INC LR4 1 ;;
    BLT.S LR4 LR8 row ;;
    SET LR4 CR0 ; INC LR13 1 ; BEQ CR0 CR0 row ;;
{% if out0_d0 > 1 %}
finish:
    HALT ;;
{% endif %}
