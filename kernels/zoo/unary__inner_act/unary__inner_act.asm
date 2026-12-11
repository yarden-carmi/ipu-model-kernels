{% set chunks = (out0_d1 + 127) // 128 %}
{# Work with a scaled quotient to avoid overflow. The reciprocal pair restores
   all but a factor of four while bounding the magnitude before the clamp. #}
{% macro load_next() %}LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; INC LR1 1{% endmacro %}
{% macro mul_store(ds) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{cr.sizes}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_s0}} {{ds}}.L {{cr.qf_in0}}.L {{cr.product}} LR0 ;;
    LD.MULT.CYCLIC LR0 {{cr.product}} LR0 ;;
    MULT.RC.VE LR0 {{cr.down}} 0 LR0 {{cr.sizes}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_s0}} {{ds}}.L {{cr.qf_in0}}.L {{cr.product}} LR0 ;;
    LD.MULT.CYCLIC LR0 {{cr.product}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.sizes}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    {{clamp(ds)}} ;;
    LD.MULT.CYCLIC LR0 {{cr.product}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.sizes}}.L {{cr.qf_in0}}.L ; ACC.SUB.FIRST ;;
    {{clamp(ds)}} ;;
    LD.MULT.CYCLIC LR0 {{cr.product}} LR0 ;;
    MULT.RC.VE LR0 {{cr.neg_four}} 0 LR0 {{cr.sizes}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1
{% endmacro %}
{% macro clamp(ds) %}
    MULT.EE LR5 {{cr.floor}} 0 LR0 {{cr.sizes}}.L {{cr.qf_in0}}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ds}}.L {{cr.qf_in0}}.L {{cr.product}} LR0
{% endmacro %}
    LD.MULT.CYCLIC LR0 {{cr.in1}} LR0 ; DEC LR1 1 ; DEC LR2 1 ; INC LR5 128 ;;
{% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut_reciprocal}} LR3 ; INC LR3 1 ;;
{% endfor %}
{# Keep reciprocal(+0), the scale for both clamp bounds, in R1. #}
    MULT.RC.VE LR0 CR0 0 LR0 {{cr.sizes}}.L {{cr.qf_in1}}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 CR0 0 LR0 {{cr.sizes}}.L {{cr.qf_in1}}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{act_s0}} {{cr.sizes}}.H {{cr.qf_in0}}.L {{cr.product}} LR0 ;;
    LD.MULT R1 LR0 {{cr.product}} ;;
    MULT.RC.VE LR0 {{cr.neg_up}} 0 LR0 {{cr.sizes}}.L {{cr.qf_in1}}.L ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE {{act_s0}} {{cr.sizes}}.H {{cr.qf_in0}}.L {{cr.product}} LR0 {% if out0_d0 == 1 %}; {{load_next()}}{% endif %} ;;
    LD.MULT R0 LR0 {{cr.product}} ;;
{% if out0_d0 > 1 %}
row:
    {{load_next()}} ;;
{% endif %}
{% if chunks <= 32 %}
{% for i in range(chunks - 1) %}
    {{mul_store(cr.sizes)}} ; {{load_next()}} ;;
{% endfor %}
{% else %}
    SET LR4 {{lr.body}} ;;
body:
    {{mul_store(cr.sizes)}} ; {{load_next()}} ; DEC LR4 1 ; BNE LR4 CR0 body ;;
{% endif %}
    {{mul_store(cr.tail)}}{% if out0_d0 > 1 %} ; BLT.S LR2 {{lr.rows}} row ;;
    HALT{% else %} ; HALT{% endif %} ;;
