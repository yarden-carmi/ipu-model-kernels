{# Gather the last dimension from the packed, transposed source. #}
{% macro gather(next, advance, ds=none) %}
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L {% if advance %}; INC LR8 1{% endif %} ; ADD LR1 LR1 {{cr.step}} {% if next %}; LD.MULT R0 LR1 {{cr.in0}}{% endif %} {% if ds is not none %}; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1{% endif %}
{%- endmacro %}
{% macro group(n, limit, ds, tag) %}
    SET LR8 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
{% if n <= 32 %}
{% for i in range(n - 1) %}
    {{gather(true, i > 0)}} ;;
{% endfor %}
    {{gather(false, n > 1, ds)}} ;;
{% else %}
    DEC LR8 1 ;;
gather_{{tag}}:
    {{gather(true, true)}} ; BLT.S LR8 {{limit}} gather_{{tag}} ;;
    {{gather(false, true, ds)}} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR6 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; DEC LR2 1 ;;
batch:
    SET LR3 LR10 ; SET LR5 LR11 ; SET LR4 CR0 ;;
feature:
    SET LR1 LR5 ; SET LR7 CR0 ;;
{% if in0_d2 >= 128 %}
chunk:
    {{group(128, cr.full_loop, cr.full_ds, 'full')}}
    INC LR7 1 ;; BLT.S LR7 {{cr.chunks}} chunk ;;
{% endif %}
{% if in0_d2 % 128 %}
    {{group(in0_d2 % 128, cr.tail_loop, cr.tail, 'tail')}}
{% endif %}
    {% if in0_d0 >= 128 %}ADD LR5 LR5 {{cr.row_inc}} ; {% endif %}ADD LR3 LR3 {{cr.lane_inc}} ; INC LR4 1 ;;
    BLT.S LR3 LR15 nowrap ;;
    DEC LR3 128 ; INC LR5 1 ;;
nowrap:
    BLT.S LR4 LR13 feature ;;
    INC LR10 1 ; INC LR6 1 ;;
    BLT.S LR10 LR15 batch_nowrap ;;
    SET LR10 CR0 ; INC LR11 1 ;;
batch_nowrap:
    BLT.S LR6 LR12 batch ;;
    HALT ;;
