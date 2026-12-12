{% set nchunks = (s0_k + 127) // 128 %}
{% macro mac(prefetch, lane) %}
    MULT.RC.VE LR0 {{ lane }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if prefetch %} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0{% endif %}
{%- endmacro %}
{% macro finish(ds) %}
    ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_in1 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_in1 }}.L {{ cr.tmp }} LR1 ; LD.MULT R1 LR15 {{ cr.in1 }} ; INC LR15 1 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR1 ; SET LR7 CR0 ;;
    SET LR15 CR0 ; SET LR13 CR0 ;;
    SET LR8 {{ cr.rows }} ; SET LR9 CR0 ; SET LR12 CR0 ;;
    INC LR9 125 ; DEC LR12 1 ; DEC LR7 1 ;;
    SET LR5 LR12 ; DEC LR15 1 ;;
    INC LR13 127 ;;
row:
    SET LR4 CR0 ; SET LR11 {{ cr.tiles }} ;;
tile:
    SET LR6 LR5 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% for j in range(nchunks) %}
{% set count = [128, s0_k - 128 * j] | min %}
    INC LR6 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR3 {{ 'LR12' if count > 1 else 'CR0' }} ;;
{% if count > 1 %}
{% if count != 128 %}    SET LR10 CR0 ;;
    INC LR10 {{ count - 1 }} ;;
    DEC LR10 2 ;;
{% endif %}
lane_{{ j }}:
    {{ mac(true, 'LR3') }} ; INC LR3 1 ; BLT.S LR3 {{ 'LR9' if count == 128 else 'LR10' }} lane_{{ j }} ;;
{% endif %}
{% if count != 128 %}    SET LR14 CR0 ;;
    INC LR14 {{ count - 1 }} ;;
{% endif %}
    {{ mac(not loop.last, 'LR13' if count == 128 else 'LR14') }} ;;
{% endfor %}
{% if s0_n % 128 %}
    BEQ LR11 CR1 tail ;;
    {{ finish(cr.full) }}
    INC LR4 1 ; DEC LR11 1 ; B tile ;;
tail:
    {{ finish(cr.tail) }}
{% else %}
    {{ finish(cr.full) }}
    INC LR4 1 ; DEC LR11 1 ; BNE LR11 CR1 tile ;;
{% endif %}
    SET LR5 LR6 ; DEC LR8 1 ; BNE LR8 CR1 row ;;
    HALT ;;
