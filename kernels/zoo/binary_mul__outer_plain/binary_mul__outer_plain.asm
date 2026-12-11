{# Gather the channel lane of each input pixel into spatial output lanes. #}
{% set h = in0_d2 %}
{% set chunks = (2*h + 127)//128 %}
{% set padded = ((2*h + 511)//512)*4 %}
{% macro gather_body(branch) %}
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR12 {{ cr.one }}.L ; INC LR12 1 ;;
    MULT.RC.VE LR1 LR8 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR12 {{ cr.one }}.L ; ADD LR7 LR7 {{ cr.blocks }} ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_c1 }}.L ; AGG.SUM LR12 {{ cr.one }}.L {% if branch %}; BLT.S LR12 LR10 {{ branch }} {% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; INC LR2 128 ;;
    INC LR2 128 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ; DEC LR4 1 ;;
    INC LR14 128 ;;
batch:
    SET LR5 CR0 ; SET LR6 LR3 ; SET LR8 CR0 ;;
channel:
    LD.MULT.CYCLIC LR5 {{ cr.c0 }} LR0 ; SET LR7 LR6 ;;
    LD.MULT.CYCLIC LR5 {{ cr.c2 }} LR1 ; SET LR9 CR0 ;;
    LD.MULT.CYCLIC LR5 {{ cr.c1 }} LR2 ;;
pair:
{% for k in range(chunks) %}
    {% set n = [128, 2*h-k*128] | min %}
    SET LR12 CR0 ; SET LR10 CR0 ;;
    DEC LR12 1 ; INC LR10 {{ n - 1 }} ;;
    {% if n <= 32 %}
        {% for j in range(n) %}
    {{ gather_body('') }}
        {% endfor %}
    {% else %}
gather_{{ k }}:
    {{ gather_body('gather_' ~ k) }}
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ (cr.tail if loop.last else cr.full) }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;;
{% endfor %}
{% for k in range(padded-chunks) %}
    MULT.EE LR0 CR0 0 LR14 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;;
{% endfor %}
    INC LR9 1 ; BLT.S LR9 {{ cr.pairs }} pair ;;
    INC LR5 1 ; INC LR8 1 ; BLT.S LR5 LR15 next_channel ;;
    ADD LR3 LR3 {{ cr.batch_stride }} ; INC LR13 1 ; BLT.S LR13 LR11 batch ;;
    HALT ;;
next_channel:
    BNE LR8 LR14 channel ;;
    SET LR8 CR0 ; INC LR6 1 ; B channel ;;
