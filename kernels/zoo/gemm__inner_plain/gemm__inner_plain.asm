{% set nchunks = (s0_k + 127) // 128 %}
{% macro mac(prefetch, lane) %}
    MULT.RC.VE LR0 {{ lane }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if prefetch %} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0{% endif %}
{%- endmacro %}
{# The last dot-product word prefetches the corresponding residual row. #}
{% macro finish(ds) %}
    SET LR14 CR0 ;;
    INC LR14 128 ;;
    MULT.VE LR14 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_weight }}.L {{ cr.tmp }} LR7 ; INC LR7 1 ;;
{% endmacro %}
{% for i in range(5) %}
    {% if i %}INC LR6 1 ;{% endif %} LD.LUT {{ i }} CR0 LR6 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR7 CR0 ;;
    SET LR15 CR0 ; SET LR13 CR0 ;;
    SET LR8 {{ cr.rows }} ; SET LR9 CR0 ; SET LR12 CR0 ;;
    INC LR9 125 ; DEC LR12 1 ; INC LR7 7 ;;
    SET LR5 LR12 ; DEC LR15 1 ;;
    INC LR13 127 ;;
row:
    SET LR4 CR0 ; SET LR11 {{ cr.tiles }} ;;
tile:
    SET LR6 LR5 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR14 {{ 'LR12' if s0_k > 1 else 'CR0' }} ;;
{% for j in range(nchunks) %}
{% set count = [128, s0_k - 128 * j] | min %}
    {% if not loop.first %}INC LR6 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR14 {{ 'LR12' if count > 1 else 'CR0' }} ;;{% endif %}
{% if count > 1 %}
{% if count != 128 %}    SET LR10 CR0 ;;
    INC LR10 {{ count - 1 }} ;;
    DEC LR10 2 ;;
{% endif %}
lane_{{ j }}:
    {{ mac(true, 'LR14') }} ; INC LR14 1 ; BLT.S LR14 {{ 'LR9' if count == 128 else 'LR10' }} lane_{{ j }} ;;
{% endif %}
{% if count != 128 %}    SET LR14 CR0 ;;
    INC LR14 {{ count - 1 }} ;;
{% endif %}
    {{ mac(not loop.last, 'LR13' if count == 128 else 'LR14') }}{% if loop.last %} ; LD.MULT R1 LR15 {{ cr.in1 }} ; INC LR15 1{% endif %} ;;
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
    SET LR13 LR1 ; SET LR14 LR2 ; SET LR12 LR3 ;;
    SET LR15 {{ cr.rows }} ; SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR2 1 ;;
    INC LR3 128 ; SET LR0 CR0 ; SET LR4 CR1 ;;
norm_row:
    SET LR5 LR2 ;;
    INC LR5 9 ;;
{% for i in range((s2_channels + 127) // 128) %}
    LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR3 ;;
    MULT.RC.VS LR3 0 LR0 {{ cr.tail if loop.last else cr.full }}.L {{ cr.qf_weight }}.L ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ cr.tail if loop.last else cr.full }}.L{% if not loop.last %} ; INC LR5 1{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_weight }}.L {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR13 CR0 LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_weight }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR14 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_weight }}.L ; ACC.ADD ; SET LR8 CR0 ; ACTIVATE.QUANTIZE rsqrt {{ cr.full }}.L {{ cr.qf_weight }}.L {{ cr.tmp }} LR0 ;;
    INC LR8 3 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_weight }}.L {{ cr.tmp }} LR8 ;;
    LD.MULT R0 LR8 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_weight }}.L ; ACC.SUB ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_weight }}.L {{ cr.tmp }} LR8 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ; ADD LR9 LR3 LR3 ;;
    MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_weight }}.L ; ACC.ADD.FIRST ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_weight }}.L {{ cr.tmp }} LR8 ;;
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR3 ;;
    DEC LR8 2 ; LD.MULT R0 LR12 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_weight }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_weight }}.L ; ACC.ADD ;;
    LD.MULT R0 LR8 {{ cr.tmp }} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_weight }}.L ; ACC.SUB ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.tmp }} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_weight }}.L ; ACC.SUB ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_weight }}.L {{ cr.tmp }} LR8 ;;
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR3 ;;
    LD.MULT R0 LR12 CR0 ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_weight }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_weight }}.L {{ cr.tmp }} LR8 ;;
    LD.MULT R0 LR8 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_weight }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_weight }}.L {{ cr.tmp }} LR8 ;;
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR9 ;;
    SET LR5 LR2 ;;
    INC LR5 9 ; SET LR7 CR0 ;;
{% for i in range((s2_channels + 127) // 128) %}
    LD.MULT R0 LR5 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_weight }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_weight }}.L {{ cr.tmp }} LR4 ;;
    LD.MULT R0 LR4 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_weight }}.L ; ACC.SUB ; INC LR4 1 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_weight }}.L {{ cr.tmp }} LR4 ;;
    LD.MULT R0 LR4 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_weight }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR9 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_weight }}.L ; ACC.ADD ; DEC LR4 1 ; LD.MULT R0 LR4 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_weight }}.L ; ACC.ADD ;;
    MULT.RC.VV LR9 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_weight }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_weight }}.L {{ cr.tmp }} LR4 ;;
    LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR3 ;;
    LD.MULT R0 LR7 {{ cr.weight }} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_weight }}.L ; ACC.ADD.FIRST ; SET LR6 LR7 ;;
    INC LR6 {{ (s2_channels + 127) // 128 }} ; LD.MULT R0 LR6 {{ cr.weight }} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_weight }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail if loop.last else cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR5 1 ; INC LR7 1 ;;
{% endfor %}
    DEC LR15 1 ; BNE LR15 CR1 norm_row ;;
    HALT ;;
