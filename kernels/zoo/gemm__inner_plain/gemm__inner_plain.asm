{% set f = cr.full ~ '.L' %}
{% set t = cr.tail ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qx = cr.scratch_qf ~ '.L' %}
{% set q = cr.scratch_qf ~ '.H' %}
{% set qw = cr.qf_weight ~ '.L' %}
{% set tiles = (s0_n + 127) // 128 %}
{% set chunks = (s0_k + 127) // 128 %}
{% macro load_w() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% macro mac(first=false) %}MULT.RC.VE LR0 LR3 0 LR0 {{ f }} {{ qi }} ; ACC.ADD{% if first %}.FIRST{% endif %}{% endmacro %}
{% macro load_residual() %}LD.MULT R0 LR5 {{ cr.in1 }}{% endmacro %}
{% for i in range(5) %}
    {% if i %}INC LR6 1 ;{% endif %} LD.LUT {{ i }} CR0 LR6 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
row:
    SET LR4 CR0 ; SET LR12 CR0 ;;
    INC LR12 8 ; DEC LR4 1 ;;
    {% for tile in range(tiles) %}
    SET LR2 LR8 ; {{ load_w() }} ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 CR0 {% if chunks > 1 %}; SET LR9 CR0{% endif %} ;;
    {% if chunks > 1 %}INC LR9 {{ chunks - 1 }} ;;{% endif %}
    {{ mac(true) }} ; {{ load_w() if s0_k > 1 else load_residual() }} ;;
    {% if chunks > 1 %}
    SET LR7 CR0 ;; INC LR7 125 ;;
full_lane_{{ tile }}:
    {{ mac() }} ; {{ load_w() }} ; INC LR3 1 ; BLT.S LR3 LR7 full_lane_{{ tile }} ;;
    {# Prefetch the next activation with the last MAC of this chunk. #}
    {{ mac() }} ; INC LR3 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; DEC LR9 1 ;;
    DEC LR3 128 ; {{ load_w() }} ; BNE LR9 CR0 full_lane_{{ tile }} ;;
    {% endif %}
    {% set last = (s0_k - 1) % 128 + 1 %}
    {% if chunks == 1 and last <= 32 %}
    {% for i in range(1, last) %}
    {{ mac() }} ; INC LR3 1 ; {{ load_residual() if loop.last else load_w() }} ;;
    {% endfor %}
    {% elif last > 1 %}
    {% if last > 2 %}
    SET LR7 CR0 ;;
    {% if last > 3 %}INC LR7 {{ last - 3 }} ;;{% endif %}
tail_lane_{{ tile }}:
    {{ mac() }} ; {{ load_w() }} ; INC LR3 1 ; BLT.S LR3 LR7 tail_lane_{{ tile }} ;;
    {% elif chunks > 1 %}
    {{ mac() }} ; {{ load_w() }} ; INC LR3 1 ;;
    {% endif %}
    {{ mac() }} ; INC LR3 1 ; {{ load_residual() }} ;;
    {% elif chunks > 1 %}
    {{ mac() }} ; INC LR3 1 ; {{ load_residual() }} ;;
    {% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ f }} {{ qx }} {{ cr.tmp }} LR12 ;;
    INC LR5 1 ; INC LR12 1 ;;
    {% endfor %}

    {# Row-local residual tiles stay live through the RMS reduction. #}
    SET LR3 CR0 ; SET LR7 CR0 ;; INC LR3 128 ; INC LR7 8 ;;
    LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR3 ;;
    {% for i in range(tiles) %}
    MULT.RC.VS LR3 0 LR0 {{ t if loop.last else f }} {{ qx }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ t if loop.last else f }}{% if not loop.last %} ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR3{% endif %} ;;
    {% endfor %}
    ACTIVATE.QUANTIZE identity {{ f }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR13 CR0 LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR14 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD ; SET LR7 CR0 ; ACTIVATE.QUANTIZE rsqrt {{ f }} {{ q }} {{ cr.tmp }} LR0 ;;
    {# One Newton correction with split mean-square and rsqrt values. #}
    INC LR7 3 ; ACTIVATE.QUANTIZE identity {{ f }} {{ q }} {{ cr.tmp }} LR7 ;;
    LD.MULT R0 LR7 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.SUB ; INC LR7 1 ; ACTIVATE.QUANTIZE identity {{ f }} {{ q }} {{ cr.tmp }} LR7 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ; ADD LR9 LR3 LR3 ;;
    MULT.RC.VS LR0 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; INC LR7 1 ; ACTIVATE.QUANTIZE identity {{ f }} {{ q }} {{ cr.tmp }} LR7 ;;
    LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR3 ;;
    DEC LR7 2 ; LD.MULT R0 LR15 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD ;;
    LD.MULT R0 LR7 {{ cr.tmp }} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ f }} {{ q }} ; ACC.SUB ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.tmp }} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ f }} {{ q }} ; ACC.SUB ; INC LR7 1 ; ACTIVATE.QUANTIZE identity {{ f }} {{ q }} {{ cr.tmp }} LR7 ;;
    LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR3 ;;
    LD.MULT R0 LR15 CR0 ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ f }} {{ q }} {{ cr.tmp }} LR7 ;;
    LD.MULT R0 LR7 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ f }} {{ q }} {{ cr.tmp }} LR7 ;;
    LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR9 ; SET LR2 LR5 ;;
    DEC LR2 {{ tiles }} ;;
    {% for i in range(tiles) %}
    SET LR7 CR0 ;; INC LR7 {{ 8 + i }} ; LD.MULT R0 LR7 {{ cr.tmp }} ;;
    MULT.VE LR0 {{ cr.input_scale }} 0 LR0 {{ f }} {{ qx }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ f }} {{ q }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.SUB ; SET LR7 CR0 ;; INC LR7 1 ; ACTIVATE.QUANTIZE identity {{ f }} {{ q }} {{ cr.tmp }} LR7 ;;
    LD.MULT R0 LR7 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR9 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VV LR9 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ f }} {{ qw }} {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR3 ; SET LR7 CR0 ;; {% if i %}INC LR7 {{ i }} ;;{% endif %}
    LD.MULT R0 LR7 {{ cr.weight }} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ f }} {{ qw }} ; ACC.ADD.FIRST ; INC LR7 {{ tiles }} ; LD.MULT R0 LR7 {{ cr.weight }} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ f }} {{ qw }} ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ t if loop.last else f }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    {% if loop.last %}DEC LR11 1{% else %}INC LR2 1{% endif %} ;;
    {% endfor %}
    {% for group in range(chunks // 128) %}INC LR8 128 ;;{% endfor %}
    {% if chunks % 128 %}INC LR8 {{ chunks % 128 }} ;{% endif %} BNE LR11 CR0 row ;;
    HALT ;;
