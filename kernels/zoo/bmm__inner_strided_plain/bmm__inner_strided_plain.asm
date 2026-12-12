{# kept isa:scratch-roundtrip: split residuals preserve nearly equal large logits across recentering. #}
{% macro lut(table) %}
    SUB LR14 LR0 CR1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR14 ; INC LR14 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SUB LR12 LR0 CR1 ; SET LR13 CR0 ;;
    INC LR13 128 ; SET LR5 CR0 ;;
head:
    LD.MULT R1 LR1 {{ cr.in0 }} ; SET LR7 LR4 ; SET LR3 CR0 ;;
    INC LR3 127 ; SET LR14 CR0 ; LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ; INC LR3 1 ; INC LR14 1 ;;
dot:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ; INC LR3 1 ; INC LR14 1 ; BLT.S LR14 LR9 dot ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR5 {{ cr.bias }} ; INC LR3 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.width }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ cr.width }}.H {{ cr.scratch_fmt }}.L {{ cr.logits }} LR0 ;;
    SET LR7 CR0 ;;
{% for i in range(4) %}
    LD.MULT R0 LR7 {{ cr.logits }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.width }}.H {{ cr.scratch_fmt }}.L ; ACC.SUB ; INC LR7 1 ; ACTIVATE.QUANTIZE identity {{ cr.width }}.H {{ cr.scratch_fmt }}.L {{ cr.logits }} LR7 ;;
{% endfor %}
    SET LR3 CR0 ;;
    INC LR3 6 ;;
    {{ lut(cr.lut_exp2) }}
    MULT.VE LR0 CR0 0 LR0 {{ cr.width }}.L {{ cr.scratch_fmt }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.width }}.L {{ cr.scratch_fmt }}.L {{ cr.logits }} LR3 ;;
    LD.MULT.CYCLIC LR3 {{ cr.logits }} LR13 ; SET LR14 CR0 ;;
    INC LR14 4 ;;
recenter:
    LD.MULT R0 LR0 {{ cr.logits }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.width }}.H {{ cr.scratch_fmt }}.L ; AGG.MAX.FIRST LR0 {{ cr.width }}.H ; ACTIVATE.QUANTIZE identity {{ cr.scratch_fmt }}.H {{ cr.scratch_fmt }}.L {{ cr.logits }} LR3 ;;
    LD.MULT R1 LR3 {{ cr.logits }} ; SET LR7 CR0 ;;
    MULT.EE LR13 {{ cr.discount }} 0 LR0 {{ cr.width }}.L {{ cr.scratch_fmt }}.L ; ACC.SUB.FIRST ; LD.MULT R0 LR7 {{ cr.logits }} ;;
{% for i in range(5) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.width }}.H {{ cr.scratch_fmt }}.L ; ACC.ADD {% if i < 4 %}; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.logits }} {% endif %} ;;
{% endfor %}
    MULT.RC.VE LR13 {{ cr.floor }} 0 LR0 {{ cr.width }}.L {{ cr.scratch_fmt }}.L ; ACC.MAX ; SET LR7 CR0 ; ACTIVATE.QUANTIZE identity {{ cr.width }}.H {{ cr.scratch_fmt }}.L {{ cr.logits }} LR7 ;;
{% for i in range(4) %}
    LD.MULT R0 LR7 {{ cr.logits }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.width }}.H {{ cr.scratch_fmt }}.L ; ACC.SUB ; INC LR7 1 ; ACTIVATE.QUANTIZE identity {{ cr.width }}.H {{ cr.scratch_fmt }}.L {{ cr.logits }} LR7 ;;
{% endfor %}
    DEC LR14 1 ; BGT.S LR14 CR1 recenter ;;
    LD.MULT R0 LR0 {{ cr.logits }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.width }}.H {{ cr.scratch_fmt }}.L ; AGG.MAX.FIRST LR0 {{ cr.width }}.H ; ACTIVATE.QUANTIZE identity {{ cr.scratch_fmt }}.H {{ cr.scratch_fmt }}.L {{ cr.logits }} LR3 ;;
    {{ lut(cr.lut_exp2) }}
    LD.MULT R1 LR3 {{ cr.logits }} ;;
    LD.MULT R0 LR0 {{ cr.logits }} ;;
    MULT.EE LR13 {{ cr.log_scale }} 0 LR0 {{ cr.width }}.L {{ cr.scratch_fmt }}.L ; ACC.SUB.FIRST ;;
    SET LR7 CR0 ; SET LR8 CR0 ;;
    INC LR8 5 ;;
{% for i in range(5) %}
    MULT.VE LR0 {{ cr.log_scale }} 0 LR0 {{ cr.width }}.H {{ cr.scratch_fmt }}.L ; ACC.ADD {% if i < 4 %}; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.logits }} {% else %}; ACTIVATE.QUANTIZE exp2 {{ cr.width }}.H {{ cr.scratch_fmt }}.L {{ cr.logits }} LR8 {% endif %} ;;
{% endfor %}
    {{ lut(cr.lut_reciprocal) }}
    LD.MULT.CYCLIC LR8 {{ cr.logits }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ cr.width }}.H {{ cr.scratch_fmt }}.L ; AGG.SUM.FIRST LR0 {{ cr.width }}.H ; ACTIVATE.QUANTIZE reciprocal {{ cr.scratch_fmt }}.H {{ cr.scratch_fmt }}.L {{ cr.logits }} LR3 ;;
    LD.MULT R1 LR3 {{ cr.logits }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.logits }} LR0 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ cr.width }}.H {{ cr.scratch_fmt }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.width }}.H {{ cr.scratch_fmt }}.L {{ cr.logits }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.logits }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.width }}.H {{ cr.scratch_fmt }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ; INC LR12 1 ;;
    ADD LR1 LR1 LR6 ; INC LR5 1 ;;
    BLT.S LR5 LR11 same_batch ;;
    SET LR5 CR0 ; ADD LR4 LR4 LR10 ; INC LR2 1 ;;
    SET LR1 LR2 ;;
same_batch:
    DEC LR15 1 ;;
    BNE LR15 CR0 head ;;
    HALT ;;
