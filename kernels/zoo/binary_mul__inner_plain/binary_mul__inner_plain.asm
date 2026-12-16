{# out[c,h,d] = in0[c,h,d] * in1[.,h,d] (row: in1 repeats over c). Row of 128 lanes: d chunk k of K = ceil(d3/128) chunks; group g = (h, k). #}
{% set K = (out0_d3 + 127) // 128 %}
{% if broadcast == 'none' %}
    {# every row has its own in1 row: rows are the flat sequence (c, h, k); one group = K rows #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR5 CR0 ; SET LR15 CR0 ;;
    DEC LR1 1 ; DEC LR2 1 ; DEC LR3 1 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
loop:
{% for k in range(K) %}
    LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR1 1 {% if k == 0 %}; INC LR5 1{% endif %} ;;
    MULT.RC.VV LR0 R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if k == K - 1 %}{{ cr.tail }}{% else %}{{ cr.full }}{% endif %}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ; INC LR3 1 {% if k == K - 1 %}; BLT.S LR5 {{ cr.ng }} loop{% endif %} ;;
{% endfor %}
{% else %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR1 CR0 ;;
    DEC LR1 1 ; SET LR3 CR0 ;;
    ADD LR3 LR3 {{ cr.wrapl }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% for k in range(K) %}
{% if k == 0 %}hloop:{% endif %}
    LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR1 1 ; SUB LR3 LR3 {{ cr.wrapx }} ; SET LR4 CR0 ;;
{% if out0_d1 > 1 %}
cloop{{ k }}:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if k == K - 1 %}{{ cr.tail }}{% else %}{{ cr.full }}{% endif %}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.d2 }} ; ADD LR3 LR3 {{ cr.d2 }} ; INC LR4 1 ; BLT.S LR4 {{ cr.cm }} cloop{{ k }} ;;
{% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if k == K - 1 %}{{ cr.tail }}{% else %}{{ cr.full }}{% endif %}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; {% if out0_d1 > 1 %}SUB LR2 LR2 {{ cr.wrapl }}{% else %}ADD LR2 LR2 CR1{% endif %} ; ADD LR3 LR3 {{ cr.d2 }} {% if k == K - 1 %}; BLT.S LR1 {{ cr.nh }} hloop{% endif %} ;;
{% endfor %}
{% endif %}
    HALT ;;
