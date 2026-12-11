{# Split the reduction at query row boundaries. A key row spans 128 tokens. #}
{% macro mac(first) -%}
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in1 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
{% macro stream() -%}
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.steps }}.H ; INC LR15 1 ; DEC LR12 1 ;
{%- endmacro %}
{% macro scale_store(half) %}
    {{ mac(false) }} INC LR15 1 ; ACTIVATE.QUANTIZE identity {{ cr.ds_pair }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.dot }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.dot }} ; SET LR12 {{ cr.k_and_slot }}.H ;;
    MULT.EE LR12 {{ cr.flush }} 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.scale }} 0 LR0 {{ cr.ds_pair }}.{{ half }} {{ cr.qf_out0 }}.L ; ACC.ADD ;;
    MULT.EE LR12 {{ cr.flush }} 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR1 ; SET LR2 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.dot }} LR1 ;;
    LD.MULT R1 LR1 {{ cr.dot }} ;;
    SET LR1 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; DEC LR4 1 ;;
head:
    SET LR7 LR1 ; SET LR8 CR0 ;;
row:
    SET LR10 CR0 ;;
tile:
    ADD LR9 LR3 LR10 ; SET LR11 LR7 ; SET LR12 {{ cr.k_and_slot }}.L ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ; SET LR15 LR2 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; DEC LR15 1 ;;
    {# Initialize the accumulator without sacrificing a one-word steady state. #}
    BEQ LR12 CR1 single ;;
    {{ mac(true) }} {{ stream() }} ;;
    {# A lane index of 128 needs a new query row before the next product. #}
    B check_lane ;;
more_query:
    SET LR15 CR0 ;;
    INC LR11 1 ; DEC LR15 1 ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ; B dispatch ;;
inner:
    {{ mac(false) }} {{ stream() }} ;;
check_lane:
    SET LR0 LR15 ;;
    DEC LR0 127 ;;
    BNE LR0 CR0 reset_zero ;;
    SET LR0 CR0 ; B more_query ;;
reset_zero:
    SET LR0 CR0 ; B dispatch ;;
dispatch:
    BNE LR12 CR1 inner ;;
finish:
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.steps }}.L full ;;
    {{ scale_store('H') }}
next_row:
    ADD LR7 LR7 {{ cr.arows }} ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.s0_m }}.L row ;;
    INC LR5 1 ; INC LR6 1 ;;
    BEQ LR5 {{ cr.heads }}.H done ;;
    SUB LR3 LR9 LR10 ; ADD LR2 LR2 {{ cr.k_and_slot }}.L ; SET LR11 CR0 ;;
    INC LR3 1 ; INC LR11 128 ;;
    ADD LR3 LR3 {{ cr.steps }}.H ;;
normalize:
    BLT.S LR2 LR11 head_ready ;;
    SUB LR2 LR2 LR11 ; INC LR1 1 ; B normalize ;;
head_ready:
    BLT.S LR6 {{ cr.heads }}.L head ;;
    ADD LR1 LR1 LR13 ; ADD LR3 LR3 LR14 ; SET LR6 CR0 ;;
    SET LR2 CR0 ; B head ;;
full:
    {{ scale_store('L') }}
    B tile ;;
single:
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    B finish ;;
done:
    HALT ;;
