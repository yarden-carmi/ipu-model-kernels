{# Gather spatial positions for one channel, preserving four-row packing. #}
{% macro gather(n, label, tail) %}
    SET LR4 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    DEC LR4 1 ;;
{% if n > 1 %}
    SET LR5 CR0 ;;
    {{ 'DEC LR5 1' if n == 2 else 'INC LR5 ' ~ (n - 3) }} ;;
{{label}}:
    MULT.EE LR12 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.one}}.L ; INC LR4 1 ; LD.MULT R0 LR1 {{cr.in0}} ; ADD LR1 LR1 {{cr.stride}} ; BLT.S LR4 LR5 {{label}} ;;
{% endif %}
    MULT.EE LR12 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.one}}.L ; INC LR4 1 ; ADD LR1 LR1 {{cr.stride}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endmacro %}
{% macro group(n, tag) %}
{% set count = n * in0_d3 %}
{% if count // 128 %}
    SET LR6 CR0 ;;
{{tag}}_chunks:
    {{ gather(128, tag ~ '_gather', cr.full) }}
    INC LR6 1 ; BLT.S LR6 {{cr.fullchunks if n == 4 else cr.partchunks}} {{tag}}_chunks ;;
{% endif %}
{% if count % 128 %}
    {{ gather(count % 128, tag ~ '_tail', cr.fulltail if n == 4 else cr.parttail) }}
{% endif %}
{% if n < 4 and (4 * in0_d3 + 127) // 128 > (count + 127) // 128 %}
    SET LR6 CR0 ;;
{{tag}}_zeros:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} CR0.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR6 1 ; BLT.S LR6 {{cr.zerochunks}} {{tag}}_zeros ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
    SET LR9 CR0 ; SET LR13 CR0 ;;
batch:
    SET LR8 CR0 ; SET LR10 LR9 ; SET LR12 CR0 ;;
channel:
    SET LR1 LR10 ;;
{% if in0_d2 >= 4 %}
{% if in0_d2 // 4 <= 8 %}
{% for g in range(in0_d2 // 4) %}
    {{ group(4, 'full_' ~ g) }}
{% endfor %}
{% else %}
    SET LR7 CR0 ;;
group_loop:
    {{ group(4, 'full') }}
    INC LR7 1 ; BLT.S LR7 {{cr.groups}} group_loop ;;
{% endif %}
{% endif %}
{% if in0_d2 % 4 %}
    {{ group(in0_d2 % 4, 'partial') }}
{% endif %}
    INC.MODP2 LR12 CR1 7 ;;
    BNZ LR12 no_channel_carry ;;
    INC LR10 1 ;;
no_channel_carry:
    INC LR8 1 ; BLT.S LR8 {{lr.channels}} channel ;;
    ADD LR9 LR9 {{cr.batchstep}} ; INC LR13 1 ; BLT.S LR13 {{lr.batches}} batch ;;
    HALT ;;
