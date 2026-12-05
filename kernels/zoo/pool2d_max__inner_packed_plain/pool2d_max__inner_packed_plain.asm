{% set pack = 128 // in0_d1 %}
{% set chunks = (in0_d3 + 127) // 128 %}
{% set candidate = [1, 128 // in0_d3] | max %}
{% set ip = candidate if in0_d2 % candidate == 0 else 1 %}
{% macro value(first, dest, p) %}
    MULT.EE {{ ('LR8' if p == 0 else 'LR13') if ip == 1 else 'LR8' }} CR1 0 LR15 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if first else '' }} {{ dest }} {{ cr.one }}.L ;;
    {% if ip > 1 %}
    INC LR8 1 ;;
    {% endif %}
    MULT.EE {{ ('LR12' if p == 0 else 'LR14') if ip == 1 else 'LR8' }} CR1 0 LR15 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.MAX {{ dest }} {{ cr.one }}.L ;;
    {% if ip > 1 %}
    INC LR8 1 ;;
    {% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR0 ;;
row:
{% for chunk in range(chunks) %}
    SET LR8 CR0 ; SET LR9 CR0 ;;
    {% set pixels = [64, out0_d3 - chunk * 64] | min %}
    {% if pixels > 0 %}
    SET LR10 CR0 ;; INC LR10 {{ pixels // pack }} ;;
pixel_{{ chunk }}:
    {% if ip == 1 %}
    SET LR12 LR8 ; SET LR13 LR8 ; SET LR14 LR8 ;;
    INC LR12 1 ; INC LR13 2 ; INC LR14 3 ;;
    {% endif %}
    SET LR3 LR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    {% if chunk %}INC LR3 {{ chunk }} ;;{% endif %}
channel_{{ chunk }}:
    LD.MULT R0 LR3 {{ cr.in0 }} ; ADD LR6 LR3 {{ cr.width }} ;;
    SET LR7 LR8 ;;
    {% for p in range(pack) %}
    {% if p %}SET LR11 LR4 ;; INC LR11 64 ;;{% endif %}
    {{ value(true, 'LR4' if p == 0 else 'LR11', p) }}
    {% endfor %}
    LD.MULT R0 {{ 'LR3' if ip > 1 else 'LR6' }} {{ cr.in0 }} ; SET LR8 LR7 ;;
    {% if ip > 1 %}INC LR8 {{ in0_d3 }} ;;{% endif %}
    {% for p in range(pack) %}
    {{ value(false, 'LR4' if p == 0 else 'LR11', p) }}
    {% endfor %}
    SET LR8 LR7 ; ADD LR3 LR3 {{ cr.ow }} ; INC LR4 1 ;;
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.count }} channel_{{ chunk }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR9 1 ; INC LR8 {{ 2 * pack }} ;;
    INC LR1 1 ;;
    BLT.S LR9 LR10 pixel_{{ chunk }} ;;
    {% endif %}
{% endfor %}
    ADD LR0 LR0 {{ cr.width }} ; INC LR2 1 ;;
    {% if ip == 1 %}ADD LR0 LR0 {{ cr.width }} ;;{% endif %}
    BLT.S LR2 {{ cr.oh }} row ;;
    HALT ;;
