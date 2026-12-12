{# Gather one output row directly from the padded input rows. Each word
   consumes the previous load; the final word stores without reading past
   the channel block. The branch sees LR8 before its increment. #}
{% macro gather(next, step_lane, ds=none) %}
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L {% if step_lane %}; INC LR8 1{% endif %} ; ADD LR1 LR1 {{cr.step}} {% if next %}; LD.MULT R0 LR1 {{cr.in0}}{% endif %} {% if ds is not none %}; INC LR2 1 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2{% endif %}
{%- endmacro %}

{% macro group(count, limit, ds, tag) %}
    SET LR8 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
{% if count <= 32 %}
{% for i in range(count - 1) %}
    {{gather(true, i > 0)}} ;;
{% endfor %}
    {{gather(false, count > 1, ds)}} ;;
{% else %}
    DEC LR8 1 ;;
element_{{tag}}:
    {{gather(true, true)}} ; BLT.S LR8 {{limit}} element_{{tag}} ;;
    {{gather(false, true, ds)}} ;;
{% endif %}
{% endmacro %}

{% macro chunk(width, tag) %}
    SET LR3 CR0 ;;
pixel_{{tag}}:
    SET LR1 LR5 ; SET LR7 CR0 ;;
{% if in0_d1 >= 128 %}
group_{{tag}}:
    {{group(128, cr.full_loop, cr.full_ds, tag ~ '_full')}}
    INC LR7 1 ;; BLT.S LR7 LR13 group_{{tag}} ;;
{% endif %}
{% if in0_d1 % 128 %}
    {{group(in0_d1 % 128, cr.tail_loop, cr.tail, tag ~ '_tail')}}
{% endif %}
    INC LR3 1 ;; BLT.S LR3 {{width}} pixel_{{tag}} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;; SET LR6 CR0 ; DEC LR2 1 ;;
batch:
    SET LR5 LR6 ; SET LR9 CR0 ;;
{% if in0_d2 >= 128 %}
chunk_full:
    {{chunk(cr.lane_end, 'full')}}
    INC LR5 1 ; INC LR9 1 ;; BLT.S LR9 {{cr.chunk_end}} chunk_full ;;
{% endif %}
{% if in0_d2 % 128 %}
    {{chunk(cr.chunk_tail, 'tail')}}
{% endif %}
    ADD LR6 LR6 {{cr.batch_step}} ; INC LR4 1 ;; BLT.S LR4 LR12 batch ;;
    HALT ;;
