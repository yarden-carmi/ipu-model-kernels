{% set chunks = (s0_k + 127) // 128 %}
{% macro mac(prefetch, lane) %}
    MULT.RC.VE LR0 {{ lane }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if prefetch %} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0{% endif %}
{%- endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR15 CR0 ;;
    SET LR8 {{ cr.rows }} ; SET LR12 CR0 ;;
    DEC LR5 1 ; DEC LR15 1 ; DEC LR12 1 ;;
row:
    SET LR4 CR0 ; SET LR11 {{ cr.tiles }} ;;
tile:
    SET LR6 LR5 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% for j in range(chunks) %}
{% set count = [128, s0_k - 128 * j] | min %}
    INC LR6 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR14 LR12 ;;
{% if count > 1 %}
    SET LR10 CR0 ;;
    INC LR10 {{ count - 3 }} ;;
lane_{{ j }}:
    {{ mac(true, 'LR14') }} ; INC LR14 1 ; BLT.S LR14 LR10 lane_{{ j }} ;;
{% endif %}
    SET LR14 CR0 ;;
    INC LR14 {{ count - 1 }} ;;
    {{ mac(not loop.last, 'LR14') }} ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ; INC LR15 1 ;;
    LD.MULT R0 LR15 {{ cr.in1 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    BEQ LR11 CR1 tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ; INC LR4 1 ; DEC LR11 1 ; B tile ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ;;
    SET LR5 LR6 ; DEC LR8 1 ; BNE LR8 CR1 row ;;
    HALT ;;
