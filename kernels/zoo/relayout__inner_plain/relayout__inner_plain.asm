{# Walk output rows in N,H,C order, reading each channel plane in place. #}
{% macro copy(ds) %}
    LD.MULT.CYCLIC LR7 {{cr.in0}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR7 1 ; INC LR2 1 ;;
{% endmacro %}
{% macro piped(ds, next) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 {% if next %}; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{cr.in0}} LR0{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ;; DEC LR2 1 ;;
batch:
    SET LR5 CR0 ; SET LR6 LR4 ;;
height:
    SET LR8 CR0 ; SET LR9 LR6 ;;
channel:
    SET LR7 LR9 ;;
{% if 1 < (in0_d3 + 127) // 128 <= 32 %}
    LD.MULT.CYCLIC LR7 {{cr.in0}} LR0 ;;
{% for b in range((in0_d3 + 127) // 128) %}
    {{piped(cr.tail if loop.last and in0_d3 % 128 else cr.full_ds, not loop.last)}}
{% endfor %}
{% else %}
{% if in0_d3 // 128 > 0 %}
    SET LR10 CR0 ;;
block:
    {{copy(cr.full_ds)}}
    INC LR10 1 ;;
    BLT.S LR10 {{cr.blocks}} block ;;
{% endif %}
{% if in0_d3 % 128 %}
    {{copy(cr.tail)}}
{% endif %}
{% endif %}
    ADD LR9 LR9 {{cr.plane_step}} ; INC LR8 1 ;;
    BLT.S LR8 {{cr.channels}} channel ;;
    ADD LR6 LR6 {{cr.row_step}} ; INC LR5 1 ;;
    BLT.S LR5 {{cr.height}} height ;;
    ADD LR4 LR4 {{cr.batch_step}} ; INC LR3 1 ;;
    BLT.S LR3 {{cr.batches}} batch ;;
    HALT ;;
