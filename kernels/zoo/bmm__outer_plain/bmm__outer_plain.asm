{% macro product(first) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.out_width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; ADD LR8 LR8 {{ cr.chunks }} ;;
{% endmacro %}
    SET LR13 CR0 ; SET LR1 CR0 ; SET LR14 CR0 ;;
    INC LR1 128 ; INC LR14 64 ; DEC LR6 1 ;;
group:
    SET LR2 {{ cr.rhs_start }} ; SET LR11 CR0 ;;
    INC LR11 {{ out0_d1 }} ;;
head:
    SET LR12 {{ cr.n }} ;;
column:
    SET LR7 CR0 ;;
chunk:
    ADD LR8 LR5 LR7 ; SET LR9 LR2 ; SET LR10 {{ cr.k }} ;;
{% if in1_d0 == 1 and k <= 2048 and k >= 2 %}
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
{% for g in range((k+63)//64) %}
{% set count = [64, k-g*64] | min %}
    SET LR3 CR0 ; LD.MULT R0 LR9 {{ cr.in1 }} ;;
{% if g == (k+63)//64-1 and count == 1 %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.out_width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% else %}
    {{ product(g == 0) }}
{% set middle = count-1-(1 if g == (k+63)//64-1 else 0) %}
{% if middle > 0 %}
    SET LR10 CR0 ;;
    INC LR10 {{ middle }} ;;
fast_{{ g }}:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.out_width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; ADD LR8 LR8 {{ cr.chunks }} ; INC LR3 1 ; DEC LR10 1 ; BNE LR10 CR1 fast_{{ g }} ;;
{% endif %}
{% if g == (k+63)//64-1 %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.out_width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ;;
{% endif %}
{% endif %}
{% if g != (k+63)//64-1 %}
    INC LR9 1 ;;
{% endif %}
{% endfor %}
    B stored ;;
{% else %}
    SET LR3 LR13 ; SET LR4 CR0 ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ; DEC LR10 1 ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; BEQ LR10 CR0 last_first ;;
    {{ product(true) }}
reduce:
    INC LR3 {{ in1_d0 }} ; INC LR4 1 ;;
    BLT.S LR3 LR1 no_lane_wrap ;;
    DEC LR3 128 ; INC LR9 1 ;;
no_lane_wrap:
    BLT.S LR4 LR14 no_pack_wrap ;;
    SET LR4 CR0 ; SET LR3 LR13 ; INC LR9 {{ ((64*in1_d0+127)//128)-(64*in1_d0//128) }} ;;
no_pack_wrap:
    LD.MULT R0 LR9 {{ cr.in1 }} ; DEC LR10 1 ;;
    BEQ LR10 CR0 last ;;
    {{ product(false) }}
    B reduce ;;
last_first:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.out_width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; B stored ;;
last:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.out_width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% endif %}
stored:
    INC LR7 1 ;;
    BLT.S LR7 {{ cr.chunks }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_width }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; B next_column ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; B chunk ;;
next_column:
    ADD LR2 LR2 {{ cr.group_advance }} ;;
    DEC LR12 1 ;;
    BNE LR12 CR0 column ;;
    ADD LR5 LR5 {{ cr.head_advance }} ; DEC LR11 1 ;;
    BNE LR11 CR0 head ;;
    INC LR13 1 ; DEC LR15 1 ;;
    BNE LR15 CR0 group ;;
    HALT ;;
