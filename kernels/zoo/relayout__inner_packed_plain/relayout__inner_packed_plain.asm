{# Copy matching physical rows, masking padding on every output row. #}
{% macro copy(ds) %}
    LD.MULT.CYCLIC LR2 {{cr.in0}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR4 ; INC LR4 1 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    SET LR9 CR0 ; DEC LR4 1 ;;
plane:
{% if in0_d3 == 14 %}
{% set n = in0_d2 // 9 %}
{% else %}
{% set n = in0_d2 %}
{% endif %}
{% if n %}
{% if n > 1 %}    SET LR8 CR0 ;;
row:
{% endif %}
{% if in0_d3 <= 128 %}
    {{copy(cr.row_ds)}}
{% else %}
{% for k in range(in0_d3 // 128) %}
    {{copy(cr.full_ds)}}
{% endfor %}
{% if in0_d3 % 128 %}{{copy(cr.last_ds)}}{% endif %}
{% endif %}
{% if n > 1 %}    INC LR8 1 ;;
    BLT.S LR8 {{cr.row_groups}} row ;;
{% endif %}
{% endif %}
{% if in0_d3 == 14 and in0_d2 % 9 %}{{copy(cr.packed_tail_ds)}}{% endif %}
    INC LR9 1 ;; BLT.S LR9 {{cr.planes}} plane ;;
    HALT ;;
