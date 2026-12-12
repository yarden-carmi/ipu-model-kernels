{# Gather each output row from the source's d1-lane layout. #}
{% macro gather(n, label, ds, bound) %}
    SET LR5 CR0 ;;
    DEC LR5 1 ;;
{{label}}:
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; INC LR5 1 ; ADD LR1 LR1 {{cr.stride}} ; LD.MULT R0 LR1 {{cr.in0}} {% if n > 1 %}; BLT.S LR5 {{bound}} {{label}}{% endif %} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR7 CR0 ;;
    SET LR6 CR0 ; DEC LR2 1 ;;
batch:
    SET LR3 CR0 ; SET LR8 CR0 ; SET LR4 LR7 ;;
lane:
    SET LR1 LR4 ; LD.MULT R0 LR1 {{cr.in0}} ;;
{% set full = in0_d2 // 128 %}
{% if full %}
{% if full <= 32 %}
{% for i in range(full) %}
    {{gather(128, 'gather_full_' ~ i, cr.full_ds, 'LR15')}}
{% endfor %}
{% else %}
    SET LR9 CR0 ;;
chunk:
    {{gather(128, 'gather_full', cr.full_ds, 'LR15')}}
    INC LR9 1 ; BLT.S LR9 {{cr.full_last}} chunk ;;
{% endif %}
{% endif %}
{% if in0_d2 % 128 %}
    {{gather(in0_d2 % 128, 'gather_tail', cr.tail_ds, cr.tail_gather_last)}}
{% endif %}
    INC LR3 1 ; INC LR8 1 ;;
    BLT.S LR3 {{cr.wrap}} no_wrap ;;
    SET LR3 CR0 ; INC LR4 1 ;;
no_wrap:
    BLT.S LR8 {{cr.lane_last}} lane ;;
    ADD LR7 LR7 {{cr.plane}} ; INC LR6 1 ;;
    BLT.S LR6 {{cr.batch_last}} batch ;;
    HALT ;;
