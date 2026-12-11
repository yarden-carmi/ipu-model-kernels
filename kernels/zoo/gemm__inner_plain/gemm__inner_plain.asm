{% set nchunks = (s0_k + 127) // 128 %}
{% macro block(label, count, ds) %}
    SET LR3 CR0 ; SET LR4 LR15 ;;
    INC LR3 {{ count }} ;;
{{ label }}:
    SET LR2 LR7 ; LD.MULT R0 LR2 {{ cr.w }} ; INC LR4 1 ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.width }}.L ; INC LR2 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% for j in range(nchunks) %}
    LD.MULT.CYCLIC LR2 {{ cr.w }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.full }}.L ; INC LR1 1 ; INC LR2 1{% if not loop.last %} ; LD.MULT R0 LR1 {{ cr.in0 }}{% else %} ; LD.MULT R0 LR5 {{ cr.in1 }}{% endif %} ;;
{% endfor %}
    MULT.EE LR6 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR4 {{ cr.width }}.L ; LD.MULT R0 LR5 {{ cr.c }} ;;
    MULT.EE LR6 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_c }}.L ; AGG.SUM LR4 {{ cr.width }}.L ; INC LR5 {{ (s0_n + 127) // 128 }} ; DEC LR3 1 ; BNE LR3 CR1 {{ label }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR8 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; SET LR15 CR0 ; SET LR13 CR0 ;;
    DEC LR15 1 ; INC LR13 127 ; SET LR14 {{ cr.tiles }} ;;
    DEC LR8 1 ; DEC LR14 1 ;;
tile:
    SET LR6 CR0 ;;
channel:
    SET LR1 CR0 ; SET LR5 LR9 ;;
{% if s0_m // 128 %}
    SET LR10 CR0 ;;
    INC LR10 {{ s0_m // 128 }} ;;
full_block:
    {{ block('full_row', 128, cr.full) }}
    DEC LR10 1 ; BNE LR10 CR1 full_block ;;
{% endif %}
{% if s0_m % 128 %}
    {{ block('tail_row', s0_m % 128, cr.tail) }}
{% endif %}
    INC LR7 {{ nchunks + 1 }} ; INC LR6 1 ; BLT.S LR6 LR13 channel ;;
    INC LR9 1 ; BLT.S LR9 LR14 tile ;;
    HALT ;;
