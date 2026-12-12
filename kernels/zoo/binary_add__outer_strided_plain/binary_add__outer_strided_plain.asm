{# Scalar gather into the packed output layout. #}
{% set chunks = (in0_d1 + 127) // 128 %}
{% set pixels = out0_d1 %}
{% macro advance(reg, n) %}
{% for i in range(n // 255) %}    INC {{ reg }} 255 ;;
{% endfor %}
{% if n % 255 %}    INC {{ reg }} {{ n % 255 }} ;;
{% endif %}
{% endmacro %}
{% macro sample(b) %}
    LD.MULT R0 LR5 {{ cr.in0 }} ; INC LR4 1 ;;
    MULT.EE LR2 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; LD.MULT R0 LR6 {{ cr.in1 }} ; INC LR5 {{ chunks }} ;;
    MULT.EE LR2 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR4 {{ cr.one }}.L {% if b < 3 %}; ADD LR6 LR6 {{ cr.source_depth }}{% endif %} ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
channel:
{% for group in range((pixels + 31) // 32) %}
    SET LR4 CR0 ; SET LR5 LR3 ; SET LR9 LR3 ;;
    DEC LR4 1 ;;
{% if group %}
    {{ advance('LR5', group * 32 * 4 * chunks) }}
    {{ advance('LR9', group * 32 * chunks) }}
{% endif %}
    SET LR7 CR0 ;;
spatial_{{ group }}:
    SET LR6 LR9 ;;
    INC LR9 {{ chunks }} ;;
{% for b in range(4) %}
    {{ sample(b) }}
{% endfor %}
    INC LR7 1 ; BLT.S LR7 {{ cr.source_width }} spatial_{{ group }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endfor %}
{% if ((pixels + 31) // 32) % 2 %}
    MULT.EE LR0 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.empty }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endif %}
    INC LR8 1 ; INC LR2 1 ; BEQ LR8 {{ cr.last_row }} finish ;;
    BLT.S LR2 {{ cr.source_stride }} channel ;;
    SET LR2 CR0 ; INC LR3 1 ; B channel ;;
finish:
    HALT ;;
