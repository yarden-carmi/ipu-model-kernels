{% set pack = 1 if in0_d2 < 14 else [1, 128 // in0_d2]|max %}
{% set full = (in0_d3 - 1) // pack %}
{% set last = 1 + (in0_d3 - 1) % pack %}
{% macro group(count, label, ds) %}
    SET LR4 CR0 ; SET LR11 CR0 ; SET LR12 CR1 ;;
    {% if count > 1 %}INC LR12 {{count - 1}} ;;{% endif %}
{{label}}_column:
    ADD LR8 LR0 LR14 ; SET LR5 CR0 ;;
    ADD LR8 LR8 LR13 ;;
{{label}}_height:
    LD.MULT R0 LR8 {{cr.in0}} ;;
    MULT.EE LR2 CR1 0 LR9 {{cr.one_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR11 {{cr.one_ds}}.L ; INC LR5 1 ; ADD LR8 LR8 {{cr.height_step}} ;;
    INC LR11 1 ; BLT.S LR11 LR15 {{label}}_not_full ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.normal_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ;;
    INC LR1 1 ; SET LR11 CR0 ;;
{{label}}_not_full:
    BLT.S LR5 {{cr.height_count}} {{label}}_height ;;
    INC LR4 1 ; ADD LR14 LR14 {{cr.channel_blocks}} ;;
    BLT.S LR4 LR12 {{label}}_column ;;
    BEQ LR11 CR0 {{label}}_done ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ;;
    INC LR1 1 ;;
{{label}}_done:
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR9 CR0 ; SET LR15 CR0 ;;
    INC LR7 128 ; INC LR15 127 ;;
batch:
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR13 CR0 ;;
channel:
    SET LR14 CR0 ; SET LR10 CR0 ;;
{% if full %}
groups:
    {{group(pack, 'normal', 'CR13')}}
    INC LR10 1 ;;
    BLT.S LR10 {{cr.full_groups}} groups ;;
{% endif %}
    {{group(last, 'final', 'CR14')}}
    INC LR2 1 ; INC LR3 1 ;;
    BLT.S LR2 LR7 no_wrap ;;
    SET LR2 CR0 ; INC LR13 1 ;;
no_wrap:
    BLT.S LR3 {{cr.channel_total}} channel ;;
    ADD LR0 LR0 {{cr.batch_rows}} ; INC LR6 1 ;;
    BLT.S LR6 {{cr.batch_total}} batch ;;
    HALT ;;
