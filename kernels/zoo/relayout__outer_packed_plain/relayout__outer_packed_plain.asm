{# Walk each packed output group in logical order, gathering from the
   neighbour's packed input.  The last group is padded to 16 items. #}
{% macro group(n, tag) %}
    SET LR6 CR0 ; SUB LR4 LR0 CR1 ;;
    MULT.EE LR0 CR0 0 LR0 {{cr.groups}}.H {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
{{tag}}_slot:
    SET LR2 LR3 ; SET LR5 CR0 ; LD.MULT R0 LR3 {{cr.in0}} ;;
{{tag}}_element:
    MULT.EE LR1 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.full_ds}}.H ; INC LR4 1 ; ADD LR2 LR2 {{cr.channel_stride}} ; LD.MULT R0 LR2 {{cr.in0}} ;;
    BNE LR4 {{cr.last_lane}} {{tag}}_notfull ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR7 ; INC LR7 1 ; SUB LR4 LR0 CR1 ;;
    MULT.EE LR0 CR0 0 LR0 {{cr.groups}}.H {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
{{tag}}_notfull:
    INC LR5 1 ; BLT.S LR5 {{cr.channel_bound}} {{tag}}_element ;;
    INC LR13 1 ;
    INC.MODP2 LR1 {{cr.lane_step}} 7 ;
    INC LR6 1 ;;
{% if in0_d0 // 128 %}
    INC LR3 {{in0_d0 // 128}} ;;
{% endif %}
{% if in0_d0 % 128 %}
    SUB LR9 LR1 {{cr.lane_step}} ;;
    BGE.S LR9 CR0 {{tag}}_nowrap ;;
    INC LR3 1 ;;
{{tag}}_nowrap:
{% endif %}
    BNE LR13 {{cr.sixtyfour}} {{tag}}_samegroup ;;
    SET LR13 CR0 ; ADD LR14 LR14 {{cr.packed_rows}} ; SET LR1 LR11 ;;
    SET LR3 LR14 ;;
{{tag}}_samegroup:
    SET LR9 CR0 ;;
    INC LR9 {{n}} ;;
    BLT.S LR6 LR9 {{tag}}_slot ;;
{% if (n * in0_d2) % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail_ds}}.{{'L' if n == 16 else 'H'}} {{cr.qf_out0}}.L {{cr.out0}} LR7 ; INC LR7 1 ;;
{% endif %}
{% for z in range((16 * in0_d2 + 127) // 128 - (n * in0_d2 + 127) // 128) %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.groups}}.H {{cr.qf_out0}}.L {{cr.out0}} LR7 ; INC LR7 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    DEC LR7 1 ; SET LR11 CR0 ; SET LR12 CR0 ;;
batch:
    SET LR14 LR12 ; SET LR3 LR12 ; SET LR1 LR11 ;;
    SET LR13 CR0 ; SET LR15 CR0 ;;
{% if in0_d1 // 16 %}
groups:
    {{group(16, 'full')}}
    INC LR15 1 ; BLT.S LR15 {{cr.groups}}.L groups ;;
{% endif %}
{% if in0_d1 % 16 %}
    {{group(in0_d1 % 16, 'tail')}}
{% endif %}
    INC.MODP2 LR11 CR1 7 ; INC LR8 1 ;;
    BNE LR11 CR0 batch_nowrap ;;
    INC LR12 1 ;;
batch_nowrap:
    BLT.S LR8 {{cr.batches}} batch ;;
    HALT ;;
