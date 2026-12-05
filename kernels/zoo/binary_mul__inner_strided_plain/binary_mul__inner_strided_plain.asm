{# Keep the per-channel scale and bias resident across pixel rows. #}
{% set split = in0_d2 >= 512 %}
{% macro affine(next_load, update, branch) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ update }} ;;
{% if split %}
    MULT.RC.VV LR2 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endif %}
    MULT.RC.VE LR1 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ADD LR11 LR11 {{ cr.blocks }} ; {% if next_load %}{{ next_load }} ; {% endif %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; {{ branch }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
    INC LR1 128 ; SET LR14 {{ cr.pixels }} ;;
    DEC LR14 1 ;;
{% if split %}
    SET LR2 LR1 ;;
    INC LR2 128 ;;
{% endif %}
chunk:
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ; SET LR12 CR0 ; SET LR10 LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR1 ; SUB LR11 LR6 {{ cr.blocks }} ;;
{% if split %}
    LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR2 ;;
{% endif %}
    LD.MULT R0 LR10 {{ cr.in0 }} ; BEQ LR14 CR0 tail ;;
pixel:
    {{ affine('ADD LR10 LR10 ' ~ cr.blocks ~ ' ; LD.MULT R0 LR10 ' ~ cr.in0, 'INC LR12 1', 'BLT.S LR12 LR14 pixel') }}
tail:
    {{ affine('', 'INC LR6 1', 'BLT.S LR6 ' ~ cr.blocks ~ ' chunk') }}
    HALT ;;
