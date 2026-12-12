{# Gather the channel lane from successive spatial rows into packed output. #}
{% macro group(n, tag) %}
{% if in0_d2 <= 32 %}
    SET LR3 LR12 ; SUB LR4 LR0 CR1 ;;
    MULT.EE LR0 CR0 0 LR0 {{cr.empty}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
{% for s in range(n) %}
    SET LR2 LR3 ; LD.MULT R0 LR3 {{cr.in0}} ;;
{% for y in range(in0_d2) %}
    MULT.EE LR1 CR1 0 LR0 {{cr.ds_pair}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.ds_pair}}.H ; INC LR4 1 ; ADD LR2 LR2 {{cr.y_stride}} ; LD.MULT R0 LR2 {{cr.in0}} ;;
{% if (s * in0_d2 + y + 1) % 128 == 0 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.ds_pair}}.L {{cr.qf_out0}}.L {{cr.out0}} LR7 ; INC LR7 1 ; SUB LR4 LR0 CR1 ;;
    MULT.EE LR0 CR0 0 LR0 {{cr.empty}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
{% endif %}
{% endfor %}
    ADD LR3 LR3 {{cr.blocks}} ;;
{% endfor %}
{% if (n * in0_d2) % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.{{'L' if n == 4 else 'H'}} {{cr.qf_out0}}.L {{cr.out0}} LR7 ; INC LR7 1 ;;
{% endif %}
{% for z in range((4 * in0_d2 + 127) // 128 - (n * in0_d2 + 127) // 128) %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.empty}}.L {{cr.qf_out0}}.L {{cr.out0}} LR7 ; INC LR7 1 ;;
{% endfor %}
    ADD LR12 LR12 {{cr.group_step}} ;;
{% else %}
    SET LR6 CR0 ; SUB LR4 LR0 CR1 ; SET LR3 LR12 ;;
    MULT.EE LR0 CR0 0 LR0 {{cr.empty}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
{{tag}}_slot:
    SET LR2 LR3 ; SET LR5 CR0 ; LD.MULT R0 LR3 {{cr.in0}} ;;
{{tag}}_element:
    MULT.EE LR1 CR1 0 LR0 {{cr.ds_pair}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.ds_pair}}.H ; INC LR4 1 ; ADD LR2 LR2 {{cr.y_stride}} ; LD.MULT R0 LR2 {{cr.in0}} ;;
    BNE LR4 LR9 {{tag}}_notfull ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.ds_pair}}.L {{cr.qf_out0}}.L {{cr.out0}} LR7 ; INC LR7 1 ; SUB LR4 LR0 CR1 ;;
    MULT.EE LR0 CR0 0 LR0 {{cr.empty}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
{{tag}}_notfull:
    INC LR5 1 ; BLT.S LR5 {{cr.y_bound}} {{tag}}_element ;;
    ADD LR3 LR3 {{cr.blocks}} ; INC LR6 1 ;;
    SET LR5 CR0 ;;
    INC LR5 {{n}} ;;
    BLT.S LR6 LR5 {{tag}}_slot ;;
{% if (n * in0_d2) % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.{{'L' if n == 4 else 'H'}} {{cr.qf_out0}}.L {{cr.out0}} LR7 ; INC LR7 1 ;;
{% endif %}
{% for z in range((4 * in0_d2 + 127) // 128 - (n * in0_d2 + 127) // 128) %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.empty}}.L {{cr.qf_out0}}.L {{cr.out0}} LR7 ; INC LR7 1 ;;
{% endfor %}
    ADD LR12 LR12 {{cr.group_step}} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR11 CR0 ; DEC LR7 1 ;;
batch:
    SET LR1 CR0 ; SET LR10 CR0 ; SET LR14 LR11 ;;
channel:
    SET LR12 LR14 ;;
{% if in0_d3 // 4 %}
    SET LR13 CR0 ;;
groups:
    {{group(4, 'full')}}
    INC LR13 1 ; BLT.S LR13 {{cr.group_bound}} groups ;;
{% endif %}
{% if in0_d3 % 4 %}
    {{group(in0_d3 % 4, 'partial')}}
{% endif %}
    INC.MODP2 LR1 CR1 7 ; INC LR10 1 ;;
    BNE LR1 CR0 channel_nowrap ;;
    INC LR14 1 ;;
channel_nowrap:
    BLT.S LR10 {{cr.channels}} channel ;;
    ADD LR11 LR11 {{cr.batch_step}} ; INC LR8 1 ; BLT.S LR8 LR15 batch ;;
    HALT ;;
