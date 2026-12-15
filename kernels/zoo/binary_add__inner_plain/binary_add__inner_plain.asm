{% macro copy_row(loop=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ; SET LR2 LR3 ; INC LR1 1 ; INC LR3 1 ; LD.MULT R0 LR1 {{ cr.in2 }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR4 LR2 LR9 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if loop %}; DEC LR5 1 ; BGT.S LR5 CR0 copy_loop{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
channel:
    LD.MULT R0 LR8 {{ cr.in0 }} ; SET LR7 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR8 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_sum }}.L {{ cr.sum }} LR8 ;;
column:
    LD.MULT R0 LR1 {{ cr.in2 }} ;;
{% set copies = (in2_d2 - 1) // 128 %}
{% if copies > 32 %}
    SET LR5 LR12 ;;
copy_loop:
    {{ copy_row(true) }}
{% else %}
{% for b in range(copies) %}
    {{ copy_row() }}
{% endfor %}
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT R0 LR8 {{ cr.sum }} ;;
    MULT.EE LR7 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_sum }}.L ; AGG.SUM.FIRST LR6 {{ cr.one }}.L ; SET LR2 LR3 ; INC LR3 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR4 LR2 LR9 ; INC LR7 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; BLT.S LR7 LR15 column ;;
    ADD LR3 LR3 LR9 ; INC LR8 1 ; BLT.S LR8 LR10 channel ;;
    HALT ;;
