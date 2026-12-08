{# Pipeline the next data load with the current product and store. #}
{% macro product(phase, tail, last=false, branch=false) %}
    MULT.RC.VV LR{{ phase }} R0 0 LR4 {{ cr.spec }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.spec }}.{{ 'H' if tail else 'L' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 {% if not last %}; LD.MULT R0 LR5 {{ cr.in0 }} ; INC LR5 1 {% if branch %}; BLT.S LR5 {{ cr.limit }} plane{% endif %}{% endif %} ;;
{% endmacro %}
{% macro copy32(window, shift) %}
    {% for i in range(4) %}
    MULT.RC.VE {{ window }} CR1 0 LR4 {{ cr.spec }}.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD10 LRD12 0 {% if i > 0 %}; ADDBI LRD10 8 ; ADDBI LRD12 8{% elif shift %}; ADDBI LRD12 96 ; SET LR3 CR1{% endif %} ;;
    {% endfor %}
{% endmacro %}
{% macro save_phase() %}
    MULT.RC.VE LR15 CR1 0 LR4 {{ cr.spec }}.L {{ cr.qf_in1 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.spec }}.L {{ cr.qf_in1 }}.L {{ cr.phasebuf }} LR9 ;;
{% endmacro %}
{% set packed = in0_d1 == 96 and in0_d3 <= 42 %}
{% if packed %}
    {# Assemble exact rotations, overwriting rather than adding padding:
       an NX8 all-zero row can decode to nonzero subnormals. #}
    SET LR4 CR0 ; SET LR1 {{ cr.slot }}.L ; SET LR2 {{ cr.slot }}.H ;;
    SET LR10 {{ cr.bytes0 }} ; SET LR11 {{ cr.bytes1 }} ; SET LR9 CR0 ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR1 ;;
    MULT.RC.VE LR1 CR1 0 LR4 {{ cr.spec }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; SET LR12 LR10 ; SET LR13 LR11 ; SET LR7 {{ cr.window }}.L ;;
    {{ copy32('LR1', true) }}
    {{ save_phase() }}
    MULT.RC.VE LR7 CR1 0 LR4 {{ cr.spec }}.L {{ cr.qf_in1 }}.L ; ACC.STRIDE 64 off on LR4 ; SET LR8 {{ cr.window }}.H ; SET LR9 CR1 ; SET LR12 {{ cr.bytes0 }} ;;
    MULT.RC.VE LR8 CR1 0 LR4 {{ cr.spec }}.L {{ cr.qf_in1 }}.L ; ACC.STRIDE 64 off on_inv LR3 ; INC LR3 1 ; SET LR13 {{ cr.bytes1 }} ;;
    {{ save_phase() }}
    INC LR7 32 ; INC LR8 32 ; INC LR9 1 ;;
    MULT.RC.VE LR8 CR1 0 LR4 {{ cr.spec }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; SET LR10 {{ cr.bytes0 }} ; SET LR11 {{ cr.bytes1 }} ;;
    {{ copy32('LR7', false) }}
    {{ save_phase() }}
    LD.MULT.CYCLIC LR4 {{ cr.phasebuf }} LR4 ; SET LR0 LR4 ; SET LR9 CR0 ;;
    LD.MULT.CYCLIC LR9 {{ cr.phasebuf }} LR1 ; INC LR9 1 ;;
    LD.MULT.CYCLIC LR9 {{ cr.phasebuf }} LR2 ; INC LR9 1 ;;
{% else %}
    SET LR4 CR0 ; SET LR0 CR0 ; LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ;;
{% endif %}
    SET LR5 CR0 ; SUB LR6 LR4 CR1 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
{% set block = (in0_d3 * 96 + 127) // 128 if packed else 1 %}
{% set groups = in0_d0 * in0_d2 * (1 if packed else in0_d3) %}
{% if groups > 1 %}
plane:
    {% for i in range(block) %}{{ product(i % 3, i == block - 1, branch=i == block - 1) }}{% endfor %}
{% endif %}
{% for i in range(block) %}{{ product(i % 3, i == block - 1, last=i == block - 1) }}{% endfor %}
    HALT ;;
