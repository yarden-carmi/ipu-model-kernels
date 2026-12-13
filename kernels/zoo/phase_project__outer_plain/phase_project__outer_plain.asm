{# A spatial tile accumulates one output channel, with one dot per pixel. #}
{% macro tile(name, count, end, ds) %}
    LD.MULT R0 LR6 {{ cr.b }} ; SET LR7 CR0 ; SET LR8 LR5 ; SET LR9 LR2 ;;
    MULT.EE LR7 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_b }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR9 {{ cr.w }} ; INC.MODP2 LR7 LR1 7 ;;
    SET LR7 CR0 ;;
{{ name }}_chunk:
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; SET LR10 LR8 ; SET LR11 CR0 ;;
    DEC LR11 1 ;;
{% if count > 1 %}
{{ name }}_pixels:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ; ADD LR10 LR10 {{ cr.chunks }} ; INC LR11 1 ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; BLT.S LR11 {{ end }} {{ name }}_pixels ;;
{% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ; ADD LR10 LR10 {{ cr.chunks }} ; INC LR7 1 ; INC LR11 1 ;;
{% if in_channels > 128 %}
    BEQ LR7 {{ cr.chunks }} {{ name }}_store ;;
    INC LR8 1 ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.w }} ; BNE CR0 CR1 {{ name }}_chunk ;;
{% endif %}
{{ name }}_store:
{% if in_channels > 128 %}
    SUB LR10 LR10 {{ cr.chunks }} ; INC LR10 1 ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; SET LR5 LR10 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR12 CR0 ;;
batch:
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR6 CR0 ;;
channel:
    SET LR5 LR4 ;;
{% set spatial = width * height %}
{% if spatial > 128 %}
    SET LR13 CR0 ;;
full_tile:
    {{ tile('full', 128, cr.fullend, cr.full) }}
    INC LR13 1 ; INC LR3 1 ;;
    BLT.S LR13 {{ cr.lasttile }} full_tile ;;
{% endif %}
    {{ tile('tail', (spatial - 1) % 128 + 1, cr.tail ~ '.H', cr.tail) }}
    INC LR3 1 ; ADD LR2 LR2 {{ cr.chunks }} ; INC LR1 1 ;;
    BEQ LR1 {{ cr.channels }} batch_end ;;
    {% if out_channels * kernel_height * kernel_width > 128 %}
    SET LR7 CR0 ;;
    INC.MODP2 LR7 LR1 7 ;;
    BNE LR7 CR0 channel ;;
    INC LR6 1 ;;
    {% endif %}
    BNE CR0 CR1 channel ;;
batch_end:
    INC LR12 1 ; ADD LR4 LR4 LR15 ;;
    BLT.S LR12 LR14 batch ;;
    HALT ;;
