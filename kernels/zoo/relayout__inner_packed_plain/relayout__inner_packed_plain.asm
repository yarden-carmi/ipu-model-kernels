{% set pack = 1 if in0_d3 < 14 else [1, 128 // in0_d3]|max %}
{% set groups = (in0_d2 + pack - 1) // pack %}
{% set chunks = (in0_d3 + 127) // 128 %}
{% macro row(ds, extra='') %}
    MULT.VE LR0 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.in0}} ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; {{extra}} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    SET LR4 CR0 ; DEC LR2 1 ;;
{% if chunks == 1 and groups <= 32 %}
plane_fast:
{% for i in range(groups) %}
    {{ row(cr.group_tail_ds if loop.last else cr.group_ds, 'INC LR4 1 ; BLT.S LR4 ' ~ cr.plane_total ~ ' plane_fast' if loop.last else '') }}
{% endfor %}
    HALT ;;
{% else %}
plane:
    SET LR5 CR0 ;;
{% if groups > 1 %}
group:
{% if chunks > 1 %}
    SET LR6 CR0 ;;
chunk:
    {{ row(cr.full_ds, 'INC LR6 1 ; BLT.S LR6 ' ~ cr.chunk_bound ~ ' chunk') }}
    {{ row(cr.width_last) }}
{% else %}
    {{ row(cr.group_ds) }}
{% endif %}
    INC LR5 1 ; BLT.S LR5 {{cr.group_bound}} group ;;
{% endif %}
{% if chunks > 1 %}
    SET LR6 CR0 ;;
last_chunk:
    {{ row(cr.full_ds, 'INC LR6 1 ; BLT.S LR6 ' ~ cr.chunk_bound ~ ' last_chunk') }}
    {{ row(cr.width_last) }}
{% else %}
    {{ row(cr.group_tail_ds) }}
{% endif %}
    INC LR4 1 ; BLT.S LR4 {{cr.plane_total}} plane ;;
    HALT ;;
{% endif %}
