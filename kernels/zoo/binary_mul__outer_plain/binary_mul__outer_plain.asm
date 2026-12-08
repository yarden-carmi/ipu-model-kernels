{% if blocks == 1 %}
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
{% if rows > 1 %}
stream:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.stream_end }} stream ;;
{% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
    HALT ;;
{% elif blocks <= 4 %}
{# Keep every broadcast row resident. Alternate R0/R1 for the input stream. #}
{% set slots = ['LR0', 'LR8', 'LR9', 'LR10'] %}
{% set group = 2 * blocks %}
{% set groups = (rows - 1) // group %}
{% set remainder = rows - groups * group %}
{% macro product(i, load_next, loop_back=false) %}
{% set mask = cr.tail if i % blocks == blocks - 1 else cr.mask %}
    MULT.RC.VV {{ slots[i % blocks] }} R{{ i % 2 }} 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1{% if load_next %} ; LD.MULT R{{ (i + 1) % 2 }} LR1 {{ cr.in0 }} ; INC LR1 1{% endif %}{% if loop_back %} ; INC LR5 1 ; BLT.S LR5 {{ cr.group_end }} pixels{% endif %} ;;
{% endmacro %}
{% for i in range(blocks) %}
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} {{ slots[i] }} ; INC LR6 1 ;;
{% endfor %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ;;
{% if groups > 0 %}
pixels:
{% for i in range(group) %}
    {{ product(i, true, i == group - 1) }}
{% endfor %}
{% endif %}
{% for i in range(remainder) %}
    {{ product(i, i < remainder - 1) }}
{% endfor %}
    HALT ;;
{% else %}
{% macro row(mask) %}
    LD.MULT R0 LR4 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
{% endmacro %}
pixel:
    SET LR4 CR0 ;;
    BGE.S LR4 {{ cr.block_end }} last ;;
block:
    {{ row(cr.mask) }}
    INC LR4 1 ; BLT.S LR4 {{ cr.block_loop_end }} block ;;
last:
    {{ row(cr.tail) }}
    INC LR5 1 ; BLT.S LR5 {{ cr.pixel_end }} pixel ;;
    HALT ;;
{% endif %}
