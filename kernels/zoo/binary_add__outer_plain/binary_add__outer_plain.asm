{# Gather each input channel into packed spatial output rows. #}
{% macro gather(n, tag) %}
{% set full = n // 128 %}
{% set tail = n % 128 %}
{% if full %}
    SET LR13 CR0 ;;
{% if full > 1 %}
    INC LR13 {{ full - 1 }} ;;
{% endif %}
    SET LR7 CR0 ;;
{{ tag }}_chunk:
    SET LR9 CR0 ;;
    DEC LR9 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{{ tag }}_pixel:
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.one }}.L ; INC LR9 1 ; ADD LR1 LR1 {{ cr.blocks }} ;;
    MULT.EE LR10 {{ cr.three }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR9 {{ cr.one }}.L ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR9 LR15 {{ tag }}_pixel ;;
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.one }}.L ; INC LR9 1 ; ADD LR1 LR1 {{ cr.blocks }} ;;
    MULT.EE LR10 {{ cr.three }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR9 {{ cr.one }}.L ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR7 1 ; BLT.S LR7 LR13 {{ tag }}_next ;;
    INC LR2 1 ; B {{ tag }}_after_full ;;
{{ tag }}_next:
    INC LR2 1 ; B {{ tag }}_chunk ;;
{{ tag }}_after_full:
{% endif %}
{% if tail %}
{% if tail > 1 %}
    SET LR14 CR0 ;;
{% if tail > 2 %}
    INC LR14 {{ tail - 2 }} ;;
{% endif %}
{% endif %}
    SET LR9 CR0 ;;
    DEC LR9 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if tail > 1 %}
{{ tag }}_tail:
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.one }}.L ; INC LR9 1 ; ADD LR1 LR1 {{ cr.blocks }} ;;
    MULT.EE LR10 {{ cr.three }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR9 {{ cr.one }}.L ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR9 LR14 {{ tag }}_tail ;;
{% endif %}
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.one }}.L ; INC LR9 1 ; ADD LR1 LR1 {{ cr.blocks }} ;;
    MULT.EE LR10 {{ cr.three }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR9 {{ cr.one }}.L ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if tag == 'full' %}{{ cr.one }}.H{% else %}{{ cr.full }}.H{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR8 CR0 ; SET LR11 CR0 ;;
    SET LR3 CR0 ; SET LR10 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR10 ;;
    INC LR10 1 ; LD.LUT 1 {{ cr.lut_exp2 }} LR10 ;;
    INC LR10 1 ; LD.LUT 2 {{ cr.lut_exp2 }} LR10 ;;
    INC LR10 1 ; LD.LUT 3 {{ cr.lut_exp2 }} LR10 ;;
    INC LR10 1 ; LD.LUT 4 {{ cr.lut_exp2 }} LR10 ;;
    SET LR10 CR0 ; LD.MULT R0 LR10 {{ cr.in0 }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.unit }} LR10 ;;
    LD.MULT R1 LR10 {{ cr.unit }} ;;
    INC LR10 128 ;;
batch:
    SET LR4 CR0 ;;
channel:
    ADD LR1 LR8 LR11 ; SET LR6 CR0 ;;
{% if out0_d2 // 4 %}
group:
    {{ gather(4 * out0_d3, 'full') }}
    INC LR6 1 ; BLT.S LR6 LR12 group ;;
{% endif %}
{% if out0_d2 % 4 %}
    {{ gather((out0_d2 % 4) * out0_d3, 'partial') }}
{% endif %}
    INC LR4 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.last_lane }} channel_more ;;
    SET LR3 CR0 ; INC LR11 1 ;;
channel_more:
    BLT.S LR4 {{ cr.channel_limit }} channel ;;
    SET LR3 CR0 ; SET LR11 CR0 ; ADD LR8 LR8 {{ cr.batch_step }} ;;
    INC LR5 1 ; BLT.S LR5 {{ cr.batch_last }} batch ;;
    HALT ;;
