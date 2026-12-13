{# Gather the channel planes into each packed output row. #}
{% macro group(n, tag, tail) %}
    SET LR7 LR3 ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
{% for s in range(n) %}
{% if in0_d1 <= 128 and 128 % in0_d1 == 0 %}
    SET LR1 LR7 ; SET LR4 CR0 ; LD.MULT R0 LR7 {{cr.in0}} ;;
fast_channel_{{tag}}_{{s}}:
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; ADD LR1 LR1 {{cr.plane}} ; INC LR5 1 ; INC LR4 1 ; BLT.S LR4 {{cr.channels}} fast_channel_{{tag}}_{{s}} ; LD.MULT R0 LR1 {{cr.in0}} ;;
{% if ((s + 1) * in0_d1) % 128 == 0 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
{% endif %}
    ADD LR7 LR7 {{cr.chunks}} ;;
{% else %}
    SET LR1 LR7 ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
channel_{{tag}}_{{s}}:
    LD.MULT R0 LR1 {{cr.in0}} ;;
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; INC LR5 1 ; ADD LR1 LR1 {{cr.plane}} ; INC LR4 1 ;;
    BLT.S LR5 LR14 no_store_{{tag}}_{{s}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
no_store_{{tag}}_{{s}}:
    BLT.S LR4 {{cr.channels}} channel_{{tag}}_{{s}} ;;
    ADD LR7 LR7 {{cr.chunks}} ;;
{% endif %}
{% endfor %}
{% if (n * in0_d1) % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tails}}.{{tail}} {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
{% set zeros = ((4 * in0_d1 + 127) // 128) - ((n * in0_d1 + 127) // 128) %}
{% if zeros %}
    SET LR1 CR0 ; SET LR4 CR0 ;;
{% for z in range((zeros - 1) // 127) %}    INC LR1 127 ;; {% endfor %}
{% if (zeros - 1) % 127 %}    INC LR1 {{(zeros - 1) % 127}} ;; {% endif %}
zero_{{tag}}:
    MULT.EE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR4 1 ; BLT.S LR4 LR1 zero_{{tag}} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR11 CR0 ;;
    DEC LR2 1 ; SET LR10 CR0 ; SET LR14 CR0 ;;
    INC LR14 127 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
batch:
    SET LR12 LR11 ; SET LR9 CR0 ; SET LR6 CR0 ;;
width:
    SET LR3 LR12 ; SET LR8 CR0 ;;
{% if in0_d2 // 4 %}
groups:
    {{group(4, 'full', 'L')}}
    ADD LR3 LR7 CR0 ; INC LR8 1 ; BLT.S LR8 {{cr.groups}} groups ;;
{% endif %}
{% if in0_d2 % 4 %}
    {{group(in0_d2 % 4, 'last', 'H')}}
{% endif %}
    INC LR6 1 ; INC LR9 1 ;;
    BLT.S LR6 LR15 width_continue ;;
    SET LR6 CR0 ; INC LR12 1 ;;
width_continue:
    BLT.S LR9 {{cr.width}} width ;;
    ADD LR11 LR11 {{cr.batchstep}} ; INC LR10 1 ; BLT.S LR10 {{cr.batches}} batch ;;
    HALT ;;
