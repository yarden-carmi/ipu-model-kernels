    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 {% if i %}; INC LR0 1{% endif %} ;;
    {% endfor %}
    SET LR3 CR0 ; SET LR8 CR0 ; SET LR11 CR0 ;;
    SET LR12 CR0 ;;
row:
    SET LR13 CR0 ;;
    INC LR13 1 ;;
    {% for s in range(2) %}
    SET LR7 CR0 ; SET LR10 CR0 ; SET LR9 {{ 'CR0' if s == 0 else 'CR14' }} ;;
    {% if s == 0 %}SET LR14 LR2 ;;{% else %}ADD LR14 LR2 {{ cr.chunks }} ;;{% endif %}
    nloop{{ s }}:
    SET LR6 LR14 ;;
    {% for c in range((in0_d3 + 127) // 128) %}
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    INC LR6 1 ;;
    LD.MULT.CYCLIC LR7 {{ cr.w }} LR8 ;;
    MULT.RC.VV LR8 R0 0 LR8 {{ cr.width }}.{{ 'H' if loop.last else 'L' }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if loop.first else '' }} LR9 {{ cr.width }}.{{ 'H' if loop.last else 'L' }} ; INC LR7 1 ;;
    LD.MULT.CYCLIC LR7 {{ cr.w }} LR8 ;;
    MULT.RC.VV LR8 R0 0 LR8 {{ cr.width }}.{{ 'H' if loop.last else 'L' }} {{ cr.qf_in0 }}.L ; AGG.SUM LR9 {{ cr.width }}.{{ 'H' if loop.last else 'L' }} ; INC LR7 1 ;;
    {% endfor %}
    INC LR9 1 ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.nl }} nloop{{ s }} ;;
    {% endfor %}
    LD.MULT R0 LR13 {{ cr.guard }} ;;
    MULT.VE LR12 CR1 0 LR12 {{ cr.width }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE relu6 {{ cr.tail }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR11 ;;
    LD.MULT R0 LR11 {{ cr.tmp }} ;;
    MULT.VE LR12 CR1 0 LR12 {{ cr.width }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    LD.MULT R0 LR13 {{ cr.guard }} ;;
    MULT.VE LR12 CR1 0 LR12 {{ cr.width }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    ACTIVATE.QUANTIZE generic {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    ADD LR2 LR14 {{ cr.chunks }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.rows }} row ;;
    HALT ;;
