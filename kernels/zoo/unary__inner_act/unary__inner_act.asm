{# Keep one reciprocal row resident across all broadcast positions. #}
{% macro product(ds, next=false) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; ADD LR3 LR3 {{ cr.chunks }}{% if next %} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.chunks }} ; INC LR5 1 ; BLT.S LR5 {{ cr.rows_before_last }} rows_{{ ds[-1] }}{% endif %} ;;
{% endmacro %}
{% macro chunk(ds) %}
    LD.MULT R0 LR2 {{ cr.in1 }} ; SUB LR3 LR2 {{ cr.chunks }} ; SET LR4 LR2 ; SET LR5 CR0 ;;
    MULT.VE LR0 {{ cr.two }} 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ ds }} {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.recip }} ;;
    MULT.VE LR0 {{ cr.two }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.recip }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% if in0_d1 > 1 %}
rows_{{ ds[-1] }}:
    {{ product(ds, true) }}
{% endif %}
    {{ product(ds) }}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR1 ; INC LR1 1 ;;
{% endfor %}
{% if in0_d3 > 128 %}
full_chunk:
    {{ chunk(cr.vector ~ '.L') }}
    INC LR2 1 ; BLT.S LR2 {{ cr.full_chunks }} full_chunk ;;
{% endif %}
    {{ chunk(cr.vector ~ '.H') }}
    HALT ;;
