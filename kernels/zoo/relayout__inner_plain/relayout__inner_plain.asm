{# Gather each pack-16 group from the row-aligned input. The writer's padded
   rows and reader's packed groups require crossing feature boundaries. #}
{% macro group(n, label) %}
    SET LR4 CR0 ; SET LR8 CR0 ;;
    DEC LR8 1 ;;
{{label}}_feature:
    SET LR3 CR0 ; SET LR5 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    DEC LR3 1 ;;
{{label}}_element:
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; INC LR3 1 ; INC LR5 1 ; INC LR8 1 ; BLT.S LR8 {{cr.store_threshold}} {{label}}_no_store ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; SET LR8 CR0 ;;
    DEC LR8 1 ; INC LR2 1 ;;
{{label}}_no_store:
    BLT.S LR5 LR14 {{label}}_not_end ;;
    INC LR1 1 ; INC LR4 1 ;;
    BLT.S LR4 {{cr.full_count if n == 16 else cr.partial_count}} {{label}}_feature ;;
{% if (n * in0_d2) % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
    INC LR2 1 ;;
{% endif %}
{% if ((16 * in0_d2 + 127) // 128) > ((n * in0_d2 + 127) // 128) %}
    SET LR9 CR0 ; DEC LR2 1 ;;
{{label}}_zero:
    MULT.EE LR0 CR0 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.zero}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR9 1 ; BLT.S LR9 {{cr.skip_minus_one}} {{label}}_zero ;;
    INC LR2 1 ;;
{% endif %}
    BEQ CR0 CR0 {{label}}_done ;;
{{label}}_not_end:
    BLT.S LR3 LR15 {{label}}_element ;;
    SET LR3 CR0 ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    DEC LR3 1 ;;
    BEQ CR0 CR0 {{label}}_element ;;
{{label}}_done:
{% endmacro %}
{% if in0_d2 == 240 and in0_d1 % 16 == 0 %}
{# Split at both source-row and destination-row boundaries. Each segment
   moves one lane per word, with the counter and branch in that word. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ;;
fast_batch:
    SET LR7 CR0 ;;
fast_group:
    SET LR9 CR0 ; SET LR10 CR0 ;;
    INC LR10 1 ;;
fast_block:
    SET LR8 CR0 ;;
    DEC LR8 1 ;;
{% for feature in range(8) %}
{% for chunk in range(15) %}
{% set pos = feature * 240 + chunk * 16 %}
{% set src = pos // 240 %}
{% set lane = pos % 240 % 128 %}
{% set dst = pos % 128 %}
{% if lane == 0 or dst == 0 %}
{% set length = [128 - lane, 128 - dst, 240 - pos % 240]|min %}
{% if lane == 0 %}
    LD.MULT R0 LR1 {{cr.in0}} ;;
    INC LR1 1 ;;
{% endif %}
    SET LR3 CR0 ; SET LR5 CR0 ;;
{% if lane %}    INC LR3 {{lane}} ;; {% endif %}
    DEC LR3 1 ; INC LR5 {{lane + length - 2}} ;;
segment_{{pos}}:
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; INC LR3 1 ; INC LR8 1 ; BLT.S LR3 LR5 segment_{{pos}} ;;
{% if dst + length == 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; SET LR8 CR0 ;;
    INC LR2 1 ; DEC LR8 1 ;;
{% endif %}
{% endif %}
{% endfor %}
{% endfor %}
    INC LR9 1 ; BLT.S LR9 LR10 fast_block ;;
    INC LR7 1 ;;
    BLT.S LR7 {{cr.groups}} fast_group ;;
    INC LR6 1 ;;
    BLT.S LR6 LR12 fast_batch ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ;;
batch:
{% if in0_d1 // 16 %}
    SET LR7 CR0 ;;
groups:
    {{group(16, 'full')}}
    INC LR7 1 ;;
    BLT.S LR7 {{cr.groups}} groups ;;
{% endif %}
{% if in0_d1 % 16 %}
    {{group(in0_d1 % 16, 'partial')}}
{% endif %}
    INC LR6 1 ;;
    BLT.S LR6 LR12 batch ;;
    HALT ;;
{% endif %}
