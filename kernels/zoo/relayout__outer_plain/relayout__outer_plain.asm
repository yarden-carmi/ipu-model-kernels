{# Gather each packed output row directly from the input's height lanes. #}
{% macro group(n, tag) %}
{% for chunk in range((2 * in0_d3 + 127) // 128) %}
{% for slot in range(n) %}
{% set begin = [slot * in0_d3, chunk * 128] | max %}
{% set end = [(slot + 1) * in0_d3, (chunk + 1) * 128] | min %}
{% if end > begin %}
    SET LR7 LR9 ; SET LR6 CR0 ; SET LR4 LR8 ;;
    ADD LR7 LR7 LR10 ; INC LR6 {{begin - chunk * 128}} ; INC LR4 {{slot}} ;;
    INC LR7 {{(begin - slot * in0_d3) * ((in0_d2 + 127) // 128)}} ; DEC LR6 1 ; LD.MULT R0 LR7 {{cr.in0}} ;;
{% if end - begin > 1 %}
    SET LR5 CR0 ; SET LR14 CR0 ;;
    INC LR14 {{end - begin - 2}} ;;
{{tag}}_{{chunk}}_{{slot}}:
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR6 {{cr.one}}.L ; INC LR6 1 ; ADD LR7 LR7 {{cr.stride}} ; LD.MULT R0 LR7 {{cr.in0}} ; INC LR5 1 ; BLT.S LR5 LR14 {{tag}}_{{chunk}}_{{slot}} ;;
{% endif %}
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR6 {{cr.one}}.L ; INC LR6 1 ;;
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {% if n == 1 and chunk * 128 >= in0_d3 %}CR0{% elif n == 1 and (chunk + 1) * 128 >= in0_d3 %}{{cr.oddtail}}{% elif n == 2 and loop.last %}{{cr.pairtail}}{% else %}{{cr.full}}{% endif %}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR9 CR0 ;;
    SET LR13 CR0 ; DEC LR2 1 ;;
channel:
    SET LR8 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
{% if in0_d2 >= 2 %}
pair:
    {{group(2, 'pair')}}
    INC LR8 2 ; INC LR11 1 ;;
    BLT.S LR8 {{cr.lanes}} no_wrap ;;
    SET LR8 CR0 ; INC LR10 1 ;;
no_wrap:
    BLT.S LR11 {{cr.pairs}} pair ;;
{% endif %}
{% if in0_d2 % 2 %}
    {{group(1, 'odd')}}
{% endif %}
    ADD LR9 LR9 {{cr.input_plane}} ; INC LR13 1 ; BLT.S LR13 {{cr.channel_total}} channel ;;
    HALT ;;
