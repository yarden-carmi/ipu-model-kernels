{% set w = in0_d3 %}
{% set chunks = (w + 127) // 128 %}
{% set group_rows = (9*w + 511)//512*4 %}
{% macro group(count, tag) %}
{% for o in range(group_rows) %}
    MULT.VE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
{% for s in range(9) %}
{% set start = [o*128,s*w]|max %}
{% set end = [(o+1)*128,(s+1)*w]|min %}
{% if s < count and start < end %}
{% for k in range((w+127)//128) %}
{% set a = [start,s*w+k*128]|max %}
{% set b = [end,s*w+(k+1)*128]|min %}
{% if a < b %}
    SET LR8 LR1 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    INC LR8 {{ s*chunks+k }} ; INC LR5 {{ (a-s*w)%128 }} ; INC LR6 {{ a-o*128 }} ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ; SET LR7 CR0 ;;
    INC LR7 {{ (a-s*w)%128 + b-a - 2 }} ; DEC LR6 1 ; DEC LR5 1 ;;
elem_{{ tag }}_{{ o }}_{{ s }}_{{ k }}:
{% for t in range(4 if (b-a)%4 == 0 else 1) %}
{% if not loop.last %}
    MULT.EE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.one }}.L ; INC LR5 1 ; INC LR6 1 ;;
{% else %}
    MULT.EE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.one }}.L ; INC LR5 1 ; INC LR6 1 ; BLT.S LR5 LR7 elem_{{ tag }}_{{ o }}_{{ s }}_{{ k }} ;;
{% endif %}
{% endfor %}
{% endif %}
{% endfor %}
{% endif %}
{% endfor %}
{% if o*128 < count*w %}
    LD.MULT R1 LR3 {{ cr.operand }} ; SET LR2 CR0 ; SET LR8 LR3 ;;
    INC LR2 128 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR3 1 ;;
{% else %}
    MULT.VE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.zero }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
{% endif %}
{% endfor %}
    INC LR1 {{ count*chunks }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ;;
channel:
    SET LR9 CR0 ;;
{% if in0_d2 // 9 %}
group_loop:
    {{ group(9, 'full') }}
    INC LR9 1 ; BLT.S LR9 {{ cr.group_limit }} group_loop ;;
{% endif %}
{% if in0_d2 % 9 %}
    {{ group(in0_d2 % 9, 'last') }}
{% endif %}
    INC LR4 1 ; BLT.S LR4 {{ cr.channel_limit }} channel ;;
    HALT ;;
