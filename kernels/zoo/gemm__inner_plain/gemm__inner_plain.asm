{% set f = cr.full ~ '.L' %}
{% set q = cr.full ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set chunks = (s0_k + 127) // 128 %}
{% set tiles = (s0_n + 127) // 128 %}
{% macro mac(lane, first=false) %}MULT.RC.VE LR0 {{ lane }} 0 LR0 {{ f }} {{ qi }} ; ACC.ADD{% if first %}.FIRST{% endif %}{% endmacro %}
{% macro weight() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% for i in range(5) %}
    {% if i %}INC LR15 1 ; {% endif %}LD.LUT {{ i }} CR0 LR15 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    INC LR12 {{ tiles }} ; INC LR13 {{ tiles + 1 }} ; INC LR14 {{ tiles - 1 }} ;;
    SET LR1 CR0 ; SET LR9 CR0 ;;
    INC LR1 127 ; INC LR9 254 ;;
    INC LR9 1 ;;
row:
    SET LR4 CR0 ; SET LR6 CR0 ; SET LR11 LR5 ;;
    DEC LR4 1 ;;
tile:
    SET LR2 LR8 ; {{ weight() }} ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 CR0 ;;
{% for j in range(chunks) %}
{% set count = [128, s0_k - j * 128] | min %}
{% if j == 0 and count > 1 %}
    {{ mac('LR3', true) }} ; {{ weight() }} ;;
{% endif %}
{% if count > (2 if j == 0 else 1) %}
    SET LR7 CR0 ;;
    {% if count + (j % 2) * 128 == 2 %}DEC LR7 1{% else %}INC LR7 {{ count + (j % 2) * 128 - 3 }}{% endif %}{% if j == 0 %} ; SET LR3 CR0{% endif %} ;;
lane_{{ j }}:
    {{ mac('LR3') }} ; {{ weight() }} ; INC LR3 1 ; BLT.S LR3 LR7 lane_{{ j }} ;;
{% endif %}
{% if count != 128 and count > 1 %}
    INC LR3 1 ;;
{% endif %}
{% if count == 1 and j != 0 %}
    INC LR3 1 ;;
{% endif %}
    {{ mac(('LR9' if j % 2 else 'LR1') if count == 128 else 'LR3', j == 0 and count == 1) }} ; INC LR2 1{% if not loop.last %} ; LD.MULT {{ 'R0' if j % 2 else 'R1' }} LR2 {{ cr.in0 }} ; SET LR3 {{ 'LR0' if j % 2 else 'LR1' }}{% else %} ; LD.MULT R0 LR11 {{ cr.in1 }}{% endif %} ;;
{% if not loop.last %}
    {{ weight() }}{% if j % 2 %} ; DEC LR3 1{% endif %} ;;
{% endif %}
{% endfor %}
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ f }} {{ q }} {{ cr.tmp }} LR6 ; INC LR11 1 ;;
    INC LR6 1 ; BLT.S LR6 LR14 tile ;;
    MULT.VE LR0 CR0 0 LR0 {{ f }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; SET LR8 LR2 ; SET LR6 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
{% macro squares(i, ds) %}
    MULT.RC.VS LR0 0 LR0 {{ ds }} {{ q }} ; AGG.SUM{% if i == 0 %}.FIRST{% endif %} LR0 {{ ds }}{% if i + 1 < tiles %} ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0{% endif %} ;;
{% endmacro %}
{% for i in range(tiles) %}
    {{ squares(i, cr.tail ~ '.L' if loop.last else f) }}
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ f }} {{ q }} {{ cr.tmp }} LR12 ; LD.MULT.CYCLIC LR0 {{ cr.scale }} LR0 ;;
    LD.MULT R0 LR12 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR0 {{ cr.epsilon }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE rsqrt {{ f }} {{ q }} {{ cr.tmp }} LR12 ; SET LR6 CR0 ;;
    INC LR1 1 ; LD.MULT R1 LR12 {{ cr.tmp }} ;;
{% macro output(ds) %}
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ f }} {{ q }} {{ cr.tmp }} LR13 ;;
    LD.MULT.CYCLIC LR13 {{ cr.tmp }} LR0 ; ADD LR7 LR6 LR12 ;;
    LD.MULT R0 LR6 {{ cr.norm }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR7 {{ cr.norm }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR6 1 ;;
    INC LR5 1 ;;
{% endmacro %}
{% for i in range(tiles) %}
    {{ output(cr.tail ~ '.L' if loop.last else f) }}
{% endfor %}
    DEC LR1 1 ; DEC LR10 1 ; BNE LR10 CR1 row ;;
    HALT ;;
