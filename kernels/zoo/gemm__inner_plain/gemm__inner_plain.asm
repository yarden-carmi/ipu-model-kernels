{% set chunks = (s0_k + 127) // 128 %}
{% macro mac(prefetch, lane) %}
    MULT.RC.VE LR0 {{ lane }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if prefetch %} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0{% endif %}
{% endmacro %}
{% for i in range(5) %}
    {% if i %}INC LR14 1 ; {% endif %}LD.LUT {{ i }} CR0 LR14 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR12 CR0 ; SET LR7 CR0 ;;
    SET LR8 {{ cr.rows }} ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR13 CR0 ; SET LR14 {{ cr.last }} ;;
    INC LR9 125 ; INC LR10 {{ (s0_k - 1) % 128 + 1 }} ; DEC LR12 1 ;;
    DEC LR10 3 ; SET LR7 LR12 ; SET LR5 LR12 ;;
    INC LR13 127 ;;
row:
    SET LR4 CR0 ; SET LR11 {{ cr.tiles }} ;;
tile:
    SET LR6 LR5 ; MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
{% for j in range(chunks) %}
{% set n = [128, s0_k - 128 * j] | min %}
    INC LR6 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR3 {{ 'LR12' if n > 1 else 'CR0' }} ;;
{% if n > 1 %}
lane_{{ j }}:
    {{ mac(true, 'LR3') }} ; INC LR3 1 ; BLT.S LR3 {{ 'LR9' if n == 128 else 'LR10' }} lane_{{ j }} ;;
{% endif %}
    {{ mac(not loop.last, 'LR13' if n == 128 else 'LR14') }} ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR15 ; INC LR7 1 ;;
    LD.MULT.CYCLIC LR15 {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR7 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD ;;
    BEQ LR11 CR1 last_tile ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR7 ; INC LR4 1 ; DEC LR11 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR7 ;;
    SET LR5 LR6 ; DEC LR8 1 ; BNE LR8 CR1 row ;;
    SET LR5 CR0 ; SET LR8 {{ cr.rows }} ; SET LR3 CR0 ;;
    INC LR3 128 ; SET LR1 LR3 ; SET LR14 LR15 ;;
    INC LR14 1 ;;
norm_row:
    SET LR6 LR5 ;;
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR3 ;;
{% for j in range((s2_channels + 127) // 128) %}
    MULT.RC.VS LR3 0 LR0 {{ cr.tail if loop.last else cr.full }}.L {{ cr.qf_out0 }}.L ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ cr.tail if loop.last else cr.full }}.L{% if not loop.last %} ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR3{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR15 ; SET LR2 {{ cr.tiles }} ;;
    LD.MULT R0 LR15 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.scale }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.scale }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE rsqrt {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR15 ; SET LR2 CR0 ;;
    LD.MULT.CYCLIC LR15 {{ cr.tmp }} LR0 ;;
{% for j in range((s2_channels + 127) // 128) %}
    LD.MULT R0 LR5 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR14 ;;
    LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR1 ;;
    LD.MULT R0 LR2 {{ cr.scale }} ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail if loop.last else cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR2 1 ;;
    INC LR5 1 ;;
{% if not loop.last %}    LD.MULT.CYCLIC LR15 {{ cr.tmp }} LR0 ;;{% endif %}
{% endfor %}
    DEC LR8 1 ; BNE LR8 CR1 norm_row ;;
    HALT ;;
