{# The seed's three-digit dot-product reduction, with row steps for K lanes. #}
{% macro group(label, pixels, ds) %}
    SET LR4 LR13 ; SET LR6 CR0 ; SET LR12 CR0 ;;
    INC LR12 {{ pixels }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{{ label }}_pixel:
    SET LR4 LR13 ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
    INC LR4 2 ;;
{% for chunk in range((k + 127) // 128) %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L{% if not loop.last %} ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1{% endif %} ;;
{% endfor %}
    INC LR6 1 ; DEC LR12 1 ; BNE LR12 CR1 {{ label }}_pixel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR13 CR0 ;;
    SET LR8 {{ cr.n }} ;;
channel:
    SET LR2 CR0 ;;
    DEC LR2 1 ;;
{% for group_idx in range(out0_d1 // 64) %}
    {{ group('full' ~ group_idx, 64, cr.group_ds) }}
{% endfor %}
{% if out0_d1 % 64 %}
    {{ group('tail', out0_d1 % 64, cr.tail_ds) }}
{% endif %}
    ADD LR13 LR13 {{ cr.weight_stride }} ; DEC LR8 1 ; BNE LR8 CR1 channel ;;
    HALT ;;
