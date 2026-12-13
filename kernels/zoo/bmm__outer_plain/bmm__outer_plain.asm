{% set tiles = (m+127)//128 %}
{% macro num(reg, value) %}
    SET {{ reg }} CR0 ;;
    {% for shift in [28,21,14,7,0] %}
    {% if value >= 2 ** (shift+7) %}
    {% for bit in range(7) %} ADD {{ reg }} {{ reg }} {{ reg }} ;; {% endfor %}
    {% endif %}
    {% if (value // (2 ** shift)) % 128 %} INC {{ reg }} {{ (value // (2 ** shift)) % 128 }} ;; {% endif %}
    {% endfor %}
{% endmacro %}

{# The recorded calls have two RHS stride conventions. The ABI currently
   exposes dimensions but not the recorded strides. #}
{% if in1_head_major | default(k > 256) %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; DEC LR3 1 ;;
    {{ num('LR15',in0_d0) }}
flat_group:
    SET LR6 CR0 ; SET LR11 CR0 ;;
    {{ num('LR12',in0_d1) }}
flat_head:
    {{ num('LR13',n) }}
flat_column:
    SET LR9 LR4 ; SET LR14 {{ cr.mtiles }} ;;
flat_tile:
    SET LR1 LR9 ; SET LR2 LR5 ; SET LR7 LR6 ;;
    SET LR8 LR11 ; {{ num('LR10',k) }}
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR2 LR2 {{ cr.flat_step }} ; ADD LR8 LR8 {{ cr.flat_step }} ; DEC LR10 1 ; B flat_advance ;;
flat_k:
    LD.MULT R0 LR2 {{ cr.in1 }} ; ADD LR1 LR1 {{ cr.a_kstep }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.flat_step }} ; ADD LR8 LR8 {{ cr.flat_step }} ; DEC LR10 1 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; BLT.S LR8 {{ cr.flat_wrap }} flat_check ;;
flat_advance:
    BLT.S LR8 {{ cr.flat_wrap }} flat_check ;;
    SUB LR2 LR2 {{ cr.flat_wrap }} ; SET LR8 CR0 ; INC.MODP2 LR7 CR1 7 ;;
    BNE LR7 CR0 flat_check ;;
    INC LR2 1 ;;
flat_check:
    BNE LR10 CR0 flat_k ;;
    BEQ LR14 CR1 flat_last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR9 1 ; DEC LR14 1 ; INC LR3 1 ; B flat_tile ;;
flat_last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; ADD LR5 LR5 {{ cr.btiles }} ; DEC LR13 1 ; BNE LR13 CR1 flat_column ;;
    SUB LR5 LR2 {{ cr.flat_step }} ; SET LR6 LR7 ;;
    ADD LR5 LR5 {{ cr.btiles }} ;;
    SET LR11 LR8 ; ADD LR4 LR4 {{ cr.mtiles }} ; DEC LR12 1 ; BNE LR12 CR1 flat_head ;;
    BEQ LR15 CR1 flat_done ;;
    {{ num('LR8',k//128) }}
    SUB LR5 LR5 LR8 ; ADD LR4 LR4 {{ cr.a_groupskip }} ; DEC LR15 1 ;;
    ADD LR5 LR5 {{ cr.flat_wrap }} ; B flat_group ;;
flat_done:
    HALT ;;
{% else %}
{# Stream A's row-position vectors, broadcasting one scalar from the
   resident RHS K chunk. The next A row is loaded in the MAC word. #}
{% macro mac(first) -%}
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
{% macro chunk(tag, count, first) %}
    LD.MULT R0 LR2 {{ cr.in1 }} ; SET LR7 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; DEC LR7 1 ;;
    {% if count > 1 %}
    {{ mac(first) }} LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ADD LR1 LR1 {{ cr.a_kstep }} ; INC LR7 1 ;;
    {% if count > 2 %}
    {{ num('LR8',count-3) }}
{{ tag }}:
    {{ mac(false) }} LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ADD LR1 LR1 {{ cr.a_kstep }} ; INC LR7 1 ; BLT.S LR7 LR8 {{ tag }} ;;
    {% endif %}
    {% endif %}
    {{ mac(first and count == 1) }} ADD LR1 LR1 {{ cr.a_kstep }} ; INC LR7 1 ; INC LR2 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; DEC LR3 1 ;;
    {{ num('LR15',in0_d0) }}
group:
    {{ num('LR12',in0_d1) }}
head:
    {{ num('LR13',n) }}
column:
    SET LR9 LR4 ;
    {% if tiles > 1 %} SET LR14 {{ cr.mtiles }} ; {% endif %} ;;
tile:
    SET LR1 LR9 ; SET LR2 LR5 ;;
    {% if k > 128 %}
    {{ chunk('initial',128,true) }}
    {% if k//128 > 1 %}
    {{ num('LR11',k//128-1) }}
middle:
    {{ chunk('full',128,false) }}
    DEC LR11 1 ; BNE LR11 CR1 middle ;;
    {% endif %}
    {% if k%128 %}
    {{ chunk('partial',k%128,false) }}
    {% endif %}
    {% else %}
    {{ chunk('initial',k,true) }}
    {% endif %}
    {% if tiles > 1 %}
    BEQ LR14 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR9 1 ; DEC LR14 1 ; INC LR3 1 ; B tile ;;
last_tile:
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; ADD LR5 LR5 {{ cr.btiles }} ; DEC LR13 1 ; BNE LR13 CR1 column ;;
    ADD LR4 LR4 {{ cr.mtiles }} ; DEC LR12 1 ; BNE LR12 CR1 head ;;
    ADD LR4 LR4 {{ cr.a_groupskip }} ; ADD LR5 LR5 {{ cr.b_groupskip }} ; DEC LR15 1 ; BNE LR15 CR1 group ;;
    HALT ;;
{% endif %}
