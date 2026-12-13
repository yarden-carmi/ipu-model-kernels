{# Pair rows in the output, reduce each dot product across K lanes. #}
{% set chunks = (k + 127) // 128 %}
{% set bs = ((in1_d2 + 255) // 256) * 2 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.groups }} ; SET LR9 CR0 ; SET LR10 CR1 ;;
    INC LR10 1 ; DEC LR2 1 ;;
batch:
    SET LR4 {{ cr.m }} ;;
pair:
    SET LR5 CR0 ; SET LR6 LR1 ; SET LR7 CR0 ;;
    SET LR8 {{ cr.n }} ;;
column:
{% for c in range(chunks) %}
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR9 ;;
    LD.MULT R0 LR6 {{ cr.in1 }} ;;
    MULT.RC.VV LR9 R0 0 LR9 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if c == 0 else '' }} LR7 {{ cr.full }}.L ; INC LR0 1 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR9 ;;
    MULT.RC.VV LR9 R0 0 LR9 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if c == 0 else '' }} LR8 {{ cr.full }}.L ; DEC LR0 1 ;;
{% endfor %}
    INC LR7 1 ; INC LR8 1 ; INC LR5 1 ;;
    INC LR6 {{ bs }} ; BLT.S LR5 {{ cr.n }} column ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR0 2 ; DEC LR4 2 ; BNE LR4 LR10 pair ;;
    ADD LR1 LR1 {{ cr.bbatch }} ; DEC LR3 1 ; BNE LR3 CR1 batch ;;
    HALT ;;
