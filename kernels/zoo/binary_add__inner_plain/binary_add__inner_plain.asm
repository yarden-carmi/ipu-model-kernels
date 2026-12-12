{% set w = in0_d3 %}
{% set h = in0_d2 %}
{% set chunks = (w + 127) // 128 %}
{% macro group(rows, tag) %}
{% for block in range((4*w+127)//128) %}
    SET LR2 CR0 ;;
    DEC LR2 1 ;;
{% for slot in range(rows) %}
{% for chunk in range(chunks) %}
{% set a = [block*128, slot*w+chunk*128] | max %}
{% set b = [(block+1)*128, slot*w+[w,(chunk+1)*128]|min] | min %}
{% if b > a %}
    SET LR4 LR1 ; SET LR5 CR0 ;;
    INC LR4 {{ slot*chunks+chunk }} ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
    INC LR5 {{ a-slot*w-chunk*128 }} ; SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR7 {{ b-a-1 }} ; DEC LR5 1 ;;
{% if b-a <= 32 %}
{% for i in range(b-a) %}
    MULT.EE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ; INC LR5 1 ;;
{% endfor %}
{% else %}
{{ tag }}_{{ block }}_{{ slot }}_{{ chunk }}:
    MULT.EE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ; INC LR5 1 ; INC LR6 1 ; BLT.S LR6 LR7 {{ tag }}_{{ block }}_{{ slot }}_{{ chunk }} ;;
{% endif %}
{% endif %}
{% endfor %}
{% endfor %}
{% if broadcast == 'scalar' %}
    LD.MULT R1 LR0 {{ cr.unit }} ;;
    MULT.VE LR3 {{ cr.three }} 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if loop.last %}{{ cr.packed_tail }}.L{% else %}CR15.L{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ;;
{% else %}
    LD.MULT R0 LR14 {{ cr.operand }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if loop.last %}{{ cr.packed_tail }}.L{% else %}CR15.L{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ;;
{% endif %}
    INC LR14 1 ;;
{% endfor %}
    INC LR1 {{ rows*chunks }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ;;
    INC LR3 128 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;;
    LD.LUT 1 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;;
    LD.LUT 2 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;;
    LD.LUT 3 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;;
    LD.LUT 4 {{ cr.lut_exp2 }} LR0 ;;
    SET LR0 CR0 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    MULT.VE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 CR15.L {{ cr.qf_in0 }}.L {{ cr.unit }} LR0 ;;
    SET LR1 CR0 ; SET LR14 CR0 ; SET LR9 CR0 ;;
channel:
{% if h // 4 %}
    SET LR8 CR0 ;;
group:
    {{ group(4, 'full') }}
    INC LR8 1 ; BLT.S LR8 {{ cr.group_count }} group ;;
{% endif %}
{% if h % 4 %}
    {{ group(h % 4, 'tail') }}
{% endif %}
    INC LR9 1 ; BLT.S LR9 {{ cr.channels_count }} channel ;;
    HALT ;;
