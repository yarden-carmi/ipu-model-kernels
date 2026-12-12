{% macro product(ds, next=false, branch='') %}
    {# Clamp both signs in the scaled domain before restoring 2^32. The
       first scratch store needs the wide exponent range to retain the
       clamped lanes beside lanes not yet clamped. #}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR8 {{ cr.bound_scale }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.wide }}.L {{ cr.recip }} LR7 ;;
    LD.MULT.CYCLIC LR7 {{ cr.recip }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.wide }}.L ; ACC.SUB.FIRST ;;
    MULT.EE LR8 {{ cr.bound_scale }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_in0 }}.L {{ cr.recip }} LR7 ;;
    LD.MULT.CYCLIC LR7 {{ cr.recip }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.prescale }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1{% if next %} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR3 1{% endif %}{{ branch }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
    SET LR5 CR0 ; SET LR2 CR0 ; DEC LR1 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR1 ; INC LR1 1{% if i == 0 %} ; DEC LR2 1 ; SET LR8 CR0{% elif i == 1 %} ; INC LR8 128 ; SET LR6 CR0{% elif i == 2 %} ; INC LR6 1 ; SET LR7 CR0{% elif i == 3 %} ; INC LR7 2{% endif %} ;;
{% endfor %}
    {# Subtract identical values to form +0 regardless of the input sign.
       Its reciprocal supplies the magnitude for the clamp in R1.
       Keep the actual scaled reciprocal in R0 for every output row. #}
    MULT.VE LR0 CR0 0 LR0 {{ cr.single }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.single }}.L {{ cr.qf_in1 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.single }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR6 ;;
    MULT.VE LR0 {{ cr.prescale }} 0 LR0 {{ cr.single }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.single }}.L {{ cr.qf_in0 }}.L {{ cr.recip }} LR0 ; LD.MULT R1 LR6 {{ cr.recip }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.recip }} ;;
{% set chunks = (out0_d1 + 127) // 128 %}
rows:
{% if chunks <= 32 %}
{% for i in range(chunks - 1) %}
    {{ product(cr.ds ~ '.L', true) }}
{% endfor %}
{% else %}
    SET LR4 CR0 ;;
chunks:
    {{ product(cr.ds ~ '.L', true, ' ; INC LR4 1 ; BLT.S LR4 ' ~ cr.full_chunks ~ ' chunks') }}
{% endif %}
{% if out0_d0 > 1 %}
    INC LR5 1 ; BGE.S LR5 LR10 last ;;
    {{ product(cr.ds ~ '.H', true, ' ; BEQ LR0 CR0 rows') }}
last:
{% endif %}
    {{ product(cr.ds ~ '.H') }}
    HALT ;;
