{% set chunks = (s0_n + 127)//128 %}
{% set f = cr.lanes ~ '.L' %}
{% set one = cr.lanes ~ '.H' %}
{% set q = cr.work_formats ~ '.L' %}
{% set u = cr.work_formats ~ '.H' %}
{% set qb = cr.qf_in0 ~ '.L' %}
{% macro ds(c) %}{{ f }}{% endmacro %}
{% macro index(reg, i) %}
    SET {{ reg }} CR0 ;;
{% if i %}    INC {{ reg }} {{ i }} ;;
{% endif %}
{% endmacro %}
{% macro lut(table) %}
    SET LR10 CR0 ;;
    DEC LR10 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR10 ; INC LR10 1 ;;
{% endfor %}
{% endmacro %}
{% macro mac(c, first=false) -%}
    MULT.RC.VE LR0 LR9 0 LR0 {{ ds(c) }} {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
    DEC LR3 1 ;;
head:
    SET LR5 LR1 ; SET LR6 LR14 ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
row:
    LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR11 CR0 ; SET LR12 CR0 ;;
    INC LR12 10 ;;
    DEC LR11 1 ;;
{% for c in range(chunks) %}
    SET LR8 LR2 ; SET LR9 CR0 ; SET LR10 LR15 ;;
{% if c %}    INC LR8 {{ c }} ;;
{% endif %}
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ; DEC LR10 2 ; DEC LR9 1 ;;
    {{ mac(c,true) }} LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ; INC LR8 {{ chunks }} ; INC LR9 1 ;;
    BEQ LR10 CR0 dot_end_{{ c }} ;;
dot_{{ c }}:
    {{ mac(c) }} LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ; INC LR8 {{ chunks }} ; INC LR9 1 ; DEC LR10 1 ; BGT.S LR10 CR1 dot_{{ c }} ;;
dot_end_{{ c }}:
    {{ mac(c) }} LD.MULT.CYCLIC LR7 {{ cr.bias }} LR0 ; INC LR7 1 ; INC LR9 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds(c) }} {{ qb }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ ds(c) }} {{ q }} {{ cr.work }} LR11 ; INC LR11 1 ;;
    LD.MULT.CYCLIC LR11 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds(c) }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds(c) }} {{ q }} {{ cr.work }} LR12 ; INC LR12 1 ;;
{% endfor %}
    {{ lut(cr.lut_exp2) }}
    SET LR9 CR0 ; SET LR10 CR0 ;;
    INC LR9 10 ; INC LR10 27 ;;
{% for c in range(chunks) %}
    LD.MULT R0 LR9 {{ cr.work }} ; INC LR9 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; AGG.MAX{{ '.FIRST' if loop.first else '' }} LR0 {{ f }} {% if loop.last %}; ACTIVATE.QUANTIZE relu {{ one }} {{ q }} {{ cr.work }} LR10{% endif %} ;;
{% endfor %}
    LD.MULT R0 LR10 {{ cr.work }} ;;
    DEC LR10 2 ; MULT.EE LR0 {{ cr.selector }} 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ one }} {{ u }} {{ cr.work }} LR10 ;;
    LD.MULT R0 LR10 {{ cr.work }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ f }} {{ u }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ one }} {{ u }} {{ cr.work }} LR10 ; INC LR10 1 ;;
    LD.MULT R1 LR10 {{ cr.work }} ; SET LR13 CR0 ;;
    INC LR13 128 ; MULT.EE LR13 CR1 0 LR0 {{ f }} {{ u }} ; ACC.ADD.FIRST ;;
    MULT.EE LR0 CR1 0 LR0 {{ f }} {{ u }} ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ one }} {{ u }} {{ cr.work }} LR10 ;;
    SET LR11 CR0 ;;
    DEC LR11 1 ;;
{% for c in range(chunks) %}
    LD.MULT R0 LR11 {{ cr.work }} ; INC LR11 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds(c) }} {{ q }} ; AGG.MAX{{ '.FIRST' if loop.first else '' }} LR0 {{ ds(c) }} {% if loop.last %}; ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.work }} LR11 ; INC LR11 1{% endif %} ;;
{% endfor %}
    LD.MULT R1 LR11 {{ cr.work }} ; SET LR12 CR0 ; SET LR13 CR0 ;;
    INC LR13 128 ; DEC LR12 1 ;;
    SET LR9 CR0 ; SET LR10 CR0 ;;
    INC LR9 10 ; INC LR10 27 ;;
{% for c in range(chunks) %}
    LD.MULT R0 LR12 {{ cr.work }} ; INC LR12 1 ;;
    MULT.VE LR0 {{ cr.log_scale }} 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.EE LR13 {{ cr.log_scale }} 0 LR0 {{ f }} {{ q }} ; ACC.SUB ; LD.MULT R0 LR9 {{ cr.work }} ; INC LR9 1 ;;
    MULT.VE LR0 {{ cr.log_scale }} 0 LR0 {{ f }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR10 {{ cr.work }} ;;
    MULT.EE LR0 {{ cr.log_scale }} 0 LR0 {{ f }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ f }} {{ u }} {{ cr.work }} LR12 ; INC LR12 28 ;;
    DEC LR12 28 ;;
{% endfor %}
    DEC LR12 {{ chunks }} ; DEC LR9 {{ chunks }} ; DEC LR10 12 ;;
{% for c in range(chunks) %}
    LD.MULT R0 LR12 {{ cr.work }} ; INC LR12 1 ;;
    MULT.VE LR0 {{ cr.log_scale }} 0 LR0 {{ ds(c) }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.EE LR13 {{ cr.log_scale }} 0 LR0 {{ ds(c) }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds(c) }} {{ q }} {{ cr.work }} LR10 ; INC LR10 1 ;;
{% endfor %}
    DEC LR10 {{ chunks }} ;;
    SET LR12 CR0 ;;
    INC LR12 20 ;;
{% for c in range(chunks) %}
    LD.MULT R0 LR9 {{ cr.work }} ; INC LR9 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds(c) }} {{ q }} ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE identity {{ ds(c) }} {{ q }} {{ cr.work }} LR12 ; INC LR12 1 ;;
{% endfor %}
    DEC LR12 {{ chunks }} ;;
{# Find a nonpositive baseline using the maximum negated gated residual. #}
{% for c in range(chunks) %}
    LD.MULT.CYCLIC LR10 {{ cr.work }} LR0 ; INC LR10 1 ;;
    LD.MULT R0 LR12 {{ cr.work }} ; INC LR12 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds(c) }} {{ q }} ; AGG.MAX{{ '.FIRST' if loop.first else '' }} LR0 {{ ds(c) }} {% if loop.last %}; ACTIVATE.QUANTIZE relu {{ one }} {{ q }} {{ cr.work }} LR12 ; DEC LR12 {{ chunks + 5 }}{% endif %} ;;
{% endfor %}
    DEC LR10 {{ chunks }} ; LD.MULT R1 LR12 {{ cr.work }} ;;
{# The offset cancels before exponentiation; the gate excludes lower high bins. #}
{% for c in range(chunks) %}
    LD.MULT.CYCLIC LR10 {{ cr.work }} LR0 ; INC LR10 1 ;;
    LD.MULT R0 LR9 {{ cr.work }} ; INC LR9 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds(c) }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds(c) }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE relu {{ ds(c) }} {{ q }} {{ cr.work }} LR10 ;;
{% endfor %}
    DEC LR10 {{ chunks }} ;;
{% for c in range(chunks) %}
    LD.MULT R0 LR10 {{ cr.work }} ; INC LR10 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds(c) }} {{ q }} ; AGG.MAX{{ '.FIRST' if loop.first else '' }} LR0 {{ ds(c) }} {% if loop.last %}; ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.work }} LR10 ; INC LR10 1{% endif %} ;;
{% endfor %}
    LD.MULT R1 LR11 {{ cr.work }} ; SET LR12 CR0 ; DEC LR9 {{ chunks }} ;;
    INC LR12 24 ; MULT.VE LR0 CR0 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ f }} {{ q }} {{ cr.work }} LR12 ;;
    LD.MULT.CYCLIC LR12 {{ cr.work }} LR0 ;;
    SET LR12 CR0 ;;
    DEC LR12 1 ;;
    {# Keep the offset at row 15 and the shifted maximum at LR10. #}
{% for c in range(chunks) %}
    LD.MULT R0 LR12 {{ cr.work }} ; INC LR12 1 ;;
    MULT.VE LR0 {{ cr.log_scale }} 0 LR0 {{ ds(c) }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.EE LR13 {{ cr.log_scale }} 0 LR0 {{ ds(c) }} {{ q }} ; ACC.SUB ; LD.MULT R0 LR9 {{ cr.work }} ; INC LR9 1 ;;
    MULT.VE LR0 {{ cr.log_scale }} 0 LR0 {{ ds(c) }} {{ q }} ; ACC.ADD ; DEC LR10 {{ chunks + 1 }} ; LD.MULT R0 LR10 {{ cr.work }} ;;
    MULT.EE LR0 {{ cr.log_scale }} 0 LR0 {{ ds(c) }} {{ q }} ; ACC.ADD ; INC LR10 {{ chunks + 1 }} ; LD.MULT R0 LR10 {{ cr.work }} ;;
    MULT.EE LR0 {{ cr.log_scale }} 0 LR0 {{ ds(c) }} {{ q }} ; ACC.SUB ;;
    MULT.RC.VE LR0 {{ cr.log_scale }} 0 LR0 {{ ds(c) }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds(c) }} {{ u }} {{ cr.work }} LR11 ; INC LR11 1 ;;
{% endfor %}
    DEC LR12 {{ chunks }} ; SET LR10 CR0 ;;
    DEC LR11 {{ chunks }} ; INC LR10 27 ;;
    {# Select the safe exponential shift without a data-dependent branch. #}
    SET LR9 CR0 ;;
    INC LR9 25 ; LD.MULT R0 LR9 {{ cr.work }} ;;
    INC LR9 1 ; LD.MULT R1 LR9 {{ cr.work }} ;;
{% for c in range(chunks) %}
    LD.MULT.CYCLIC LR10 {{ cr.work }} LR0 ; INC LR10 1 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ f }} {{ u }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR11 {{ cr.work }} LR0 ; INC LR11 1 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ f }} {{ u }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ f }} {{ u }} {{ cr.work }} LR11 ;;
{% endfor %}
    INC LR12 {{ chunks }} ;;
    {{ lut(cr.lut_rsqrt) }}
    INC LR12 1 ;;
{% for c in range(chunks) %}
    LD.MULT.CYCLIC LR12 {{ cr.work }} LR0 ; INC LR12 1 ;;
    MULT.RC.VS LR0 0 LR0 {{ ds(c) }} {{ u }} ; AGG.SUM{{ '.FIRST' if loop.first else '' }} LR0 {{ ds(c) }} {% if loop.last %}; ACTIVATE.QUANTIZE rsqrt {{ one }} {{ u }} {{ cr.work }} LR11 ; INC LR11 1{% endif %} ;;
{% endfor %}
    LD.MULT R1 LR11 {{ cr.work }} ; SET LR12 CR0 ;;
    INC LR12 {{ chunks }} ; INC LR11 1 ;;
{% for c in range(chunks) %}
    LD.MULT.CYCLIC LR12 {{ cr.work }} LR0 ; INC LR12 1 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds(c) }} {{ u }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds(c) }} {{ u }} {{ cr.work }} LR11 ;;
    LD.MULT.CYCLIC LR11 {{ cr.work }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ ds(c) }} {{ u }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds(c) }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
{% endfor %}
    ADD LR5 LR5 LR4 ; DEC LR6 1 ; BGT.S LR6 CR1 row ;;
    SET LR2 LR8 ; INC LR1 1 ;;
    INC LR2 1 ;;
    BLT.S LR1 LR4 head ;;
    HALT ;;
