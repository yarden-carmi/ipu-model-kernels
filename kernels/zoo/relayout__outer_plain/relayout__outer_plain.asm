{# Gather from the required channel-lane layout into packed spatial rows. #}
{% macro row(n, ds, tag) %}
{% if n > 0 %}
    SUB LR8 LR0 CR1 ; LD.MULT R0 LR6 {{cr.in0}} ; ADD LR6 LR6 {{cr.pixel_stride}} ;;
{% if n > 1 %}
    SET LR14 CR0 ;;
{% if n == 2 %}    DEC LR14 1 ;;{% elif n > 3 %}    INC LR14 {{n - 3}} ;;{% endif %}
{{tag}}:
    MULT.EE LR5 CR1 0 LR0 {{cr.ds_pair}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.ds_pair}}.H ; INC LR8 1 ; LD.MULT R0 LR6 {{cr.in0}} ; ADD LR6 LR6 {{cr.pixel_stride}} ; BLT.S LR8 LR14 {{tag}} ;;
{% endif %}
    MULT.EE LR5 CR1 0 LR0 {{cr.ds_pair}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.ds_pair}}.H ; INC LR8 1 ; INC LR7 1 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR7 ;;
{% else %}
    MULT.EE LR0 CR0 0 LR0 {{cr.ds_pair}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR7 1 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.ds_pair}}.L {{cr.qf_out0}}.L {{cr.out0}} LR7 ;;
{% endif %}
{% endmacro %}
{% macro group(valid, tag, tailds) %}
{% for i in range((4 * in0_d3 + 127) // 128) %}
{% set n = [128, [0, valid * in0_d3 - i * 128] | max] | min %}
    {{row(n, cr.ds_pair ~ '.L' if n == 128 else tailds ~ '.L', tag ~ '_' ~ i)}}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SUB LR7 LR0 CR1 ;;
batch:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR10 CR0 ;;
channel:
    ADD LR6 LR3 LR10 ; SET LR9 CR0 ;;
    SUB LR6 LR6 {{cr.pixel_stride}} ;;
{% if 1 <= in0_d2 // 4 <= 8 %}
{% for g in range(in0_d2 // 4) %}
    {{group(4, 'full_' ~ g, cr.full_tail)}}
{% endfor %}
{% elif in0_d2 // 4 %}
group_full:
    {{group(4, 'full', cr.full_tail)}}
    INC LR9 1 ; BLT.S LR9 {{cr.group_bound}} group_full ;;
{% endif %}
{% if in0_d2 % 4 %}
    {{group(in0_d2 % 4, 'tail', cr.last_tail)}}
{% endif %}
{% if in0_d1 > 128 %}
    INC LR4 1 ; INC.MODP2 LR5 CR1 7 ;;
    BNE LR5 LR0 no_wrap ;;
    INC LR10 1 ;;
no_wrap:
{% else %}
    INC LR4 1 ; INC LR5 1 ;;
{% endif %}
    BLT.S LR4 {{cr.channel_bound}} channel ;;
    ADD LR3 LR3 {{cr.batch_stride}} ; INC LR1 1 ; BLT.S LR1 {{cr.batch_bound}} batch ;;
    HALT ;;
