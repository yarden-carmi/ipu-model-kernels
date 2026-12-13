{% macro num(reg, value) %}
    SET {{ reg }} CR0 ;;
    {% for digit in (value | string) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
    SET LR15 {{ reg }} ; ADD {{ reg }} {{ reg }} {{ reg }} ;;
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
    ADD {{ reg }} {{ reg }} LR15 ;;
    INC {{ reg }} {{ digit }} ;;
    {% endfor %}
{% endmacro %}
{% macro map(reg, start, step) %}
    {{ num('LR' ~ reg, start + (start+step)*256 + (start+2*step)*65536 + (start+3*step)*16777216) }}
    {{ num('LR' ~ (reg+1), (start+4*step) + (start+5*step)*256 + (start+6*step)*65536 + (start+7*step)*16777216) }}
{% endmacro %}
{% set width = 128 // in1_d0 %}
{% set fast = in1_d0 == 4 and n == 2*width %}
{% set rhs_pitch = ((64*in1_d0+127)//128)*((in1_d1+63)//64) %}
{% set step = (n+127)//128 %}
{# Extract one batch's columns from two adjacent packed RHS rows.
   The gathered row feeds every query before advancing to the next head. #}
{% if fast %}
    SET LR14 CR0 ; SET LR12 CR0 ; SET LR7 CR0 ;;
    DEC LR12 1 ; SET LR6 LR13 ;;
    {{ map(0,0,in1_d0) }}
    {{ map(2,0,1) }}
    {{ num('LR5',in0_d0) }}
prepare_group:
    SET LR13 LR6 ; LD.MULT R0 LR13 {{ cr.in1 }} ;;
prepare_rhs:
    INC LR13 1 ;;
    {% for block in range(2) %}
    {% for i in range(4) %}
    MULT.VE LR14 CR1 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD0 LRD2 0 ;
    {% if i > 0 %} ADDBI LRD0 32 ; {% endif %}
    {% if block or i > 0 %} ADDBI LRD2 8 ; {% endif %}
    {% if not block and i == 3 %} LD.MULT R0 LR13 {{ cr.in1 }} ; {% endif %}
    {% if block and i == 3 %} ACTIVATE.QUANTIZE identity {{ cr.ds }}.H {{ cr.qf_in1 }}.L {{ cr.rhs }} LR12 ; INC LR12 1 ; {% endif %} ;;
    {% endfor %}
    ADDBI LRD0 -96 ; {% if block %} ADDBI LRD2 -56 ; {% endif %} ;;
    {% endfor %}
    INC LR13 {{ rhs_pitch-1 }} ;;
    BLT.S LR13 {{ cr.rhs_end }} rhs_next ;;
    DEC LR5 1 ; BEQ LR5 CR1 compute ;;
    ADDBI LRD0 1 ; B prepare_group ;;
rhs_next:
    LD.MULT R0 LR13 {{ cr.in1 }} ; B prepare_rhs ;;
{% else %}
    SET LR14 CR0 ; SET LR12 CR0 ; SET LR7 CR0 ;;
    SET LR0 CR0 ; DEC LR12 1 ; SET LR6 LR13 ;;
    {{ num('LR5',in0_d0) }}
gather_group:
    SET LR13 LR6 ;;
gather_rhs:
    {{ num('LR1',n) }}
    ADD LR2 LR13 LR0 ; SET LR3 LR7 ; SET LR4 CR0 ;;
    SET LR15 LR2 ; INC LR4 64 ;;
gather_tile:
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR8 CR0 ;;
    INC LR8 128 ;;
gather_lane:
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
    MULT.EE LR3 CR1 0 LR14 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD14 LRD10 7 ; DEC LR1 1 ; BEQ LR1 CR1 gather_tail ;;
    DEC LR4 1 ; BEQ LR4 CR1 gather_pack ;;
    {% if in1_d0//128 %} INC LR2 {{ in1_d0//128 }} ;; {% endif %}
    {% if in1_d0%128 %}
    INC LR3 {{ in1_d0%128 }} ;;
    BLT.S LR3 {{ cr.limits }}.L gather_advance ;;
    DEC LR3 128 ; INC LR2 1 ; B gather_advance ;;
    {% else %} B gather_advance ;; {% endif %}
gather_pack:
    INC LR15 {{ (64*in1_d0+127)//128 }} ; SET LR3 LR7 ; INC LR4 64 ;;
    SET LR2 LR15 ;;
gather_advance:
    ADDBI LRD10 1 ; DEC LR8 1 ; BNE LR8 CR1 gather_lane ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_in1 }}.L {{ cr.rhs }} LR12 ; INC LR12 1 ; B gather_tile ;;
gather_tail:
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.H {{ cr.qf_in1 }}.L {{ cr.rhs }} LR12 ; INC LR12 1 ; ADD LR13 LR13 {{ cr.rhs_pitch }} ;;
    BLT.S LR13 {{ cr.rhs_end }} gather_rhs ;;
    DEC LR5 1 ; BEQ LR5 CR1 compute ;;
    INC LR7 1 ;;
    BLT.S LR7 {{ cr.limits }}.L gather_group ;;
    SET LR7 CR0 ; INC LR0 1 ; B gather_group ;;
{% endif %}

{% macro mac(first) %}
    MULT.RC.VE LR14 LR7 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{% endmacro %}
{% macro chunk(tag, count, first) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR7 CR0 ; SET LR8 CR0 ;;
    INC LR8 {{ count }} ; LD.MULT.CYCLIC LR2 {{ cr.rhs }} LR14 ; DEC LR7 1 ;;
    {% if count > 1 %}
    {{ mac(first) }} LD.MULT.CYCLIC LR2 {{ cr.rhs }} LR14 ; INC LR2 {{ step }} ; INC LR7 1 ; DEC LR8 1 ;;
    {% if count > 2 %}
    DEC LR8 1 ;;
{{ tag }}:
    {{ mac(false) }} LD.MULT.CYCLIC LR2 {{ cr.rhs }} LR14 ; INC LR2 {{ step }} ; INC LR7 1 ; DEC LR8 1 ; BNE LR8 CR1 {{ tag }} ;;
    {% endif %}
    {% endif %}
    {{ mac(first and count == 1) }} INC LR7 1 ; INC LR2 {{ step }} ;;
{% endmacro %}
compute:
    SET LR3 CR0 ;;
    DEC LR3 1 ;;
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR13 CR0 ;;
    {{ num('LR5',in0_d0) }}
group:
    SET LR6 CR0 ;;
    {{ num('LR12',in0_d1) }}
head:
    SET LR9 LR4 ;;
    {{ num('LR7',m) }}
    SET LR0 LR7 ;;
row:
    SET LR11 CR0 ;;
tile:
    SET LR1 LR9 ; ADD LR2 LR13 LR11 ;;
    {% if k > 128 %}
    {{ chunk('initial',128,true) }}
    {% if k//128 > 1 %}
    {{ num('LR6',k//128-1) }}
middle:
    INC LR1 1 ;;
    {{ chunk('full',128,false) }}
    DEC LR6 1 ; BNE LR6 CR1 middle ;;
    {% endif %}
    {% if k%128 %}
    INC LR1 1 ;;
    {{ chunk('partial',k%128,false) }}
    {% endif %}
    {% else %}
    {{ chunk('initial',k,true) }}
    {% endif %}
    {% if n > 128 %}
    BGE.S LR11 {{ cr.limits }}.H last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR11 1 ; B tile ;;
last_tile:
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; ADD LR9 LR9 {{ cr.head_a }} ; DEC LR0 1 ; BNE LR0 CR1 row ;;
    ADD LR4 LR4 {{ cr.atiles }} ; ADD LR13 LR13 {{ cr.head_b }} ; DEC LR12 1 ; BNE LR12 CR1 head ;;
    {{ num('LR6',(m-1)*in0_d1*((in0_d3+127)//128)) }}
    ADD LR4 LR4 LR6 ; DEC LR5 1 ; BNE LR5 CR1 group ;;
    HALT ;;
