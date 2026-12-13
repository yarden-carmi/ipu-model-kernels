{% set atiles = (in0_d2+127)//128 %}
{% set btiles = (in1_d1+127)//128 %}
{% set headstep = in0_d3*atiles %}
{% macro num(reg, value) %}
    SET {{ reg }} CR0 ;;
    {% for shift in [28,21,14,7,0] %}
    {% if value >= 2 ** (shift+7) %}
    {% for bit in range(7) %} ADD {{ reg }} {{ reg }} {{ reg }} ;; {% endfor %}
    {% endif %}
    {% if (value // (2 ** shift)) % 128 %} INC {{ reg }} {{ (value // (2 ** shift)) % 128 }} ;; {% endif %}
    {% endfor %}
{% endmacro %}

{# Retain the vector/scalar MAC, with the RHS vector on output-column
   lanes. The A view maps (head,row) to physical position row*H+head. #}
{% macro mac(first) -%}
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
{% macro load_pair() %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; ADD LR1 LR1 {{ cr.atiles }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ; ADD LR2 LR2 {{ cr.btiles }} ;;
{% endmacro %}
{% macro advance(lane, base, step, tag) %}
    {% if step//in0_d2 %}
    {{ num('LR7', (step//in0_d2)*headstep) }}
    ADD {{ base }} {{ base }} LR7 ;;
    {% endif %}
    {% if step%in0_d2 %}
    {% if step%in0_d2 <= 127 %}
    INC {{ lane }} {{ step%in0_d2 }} ;;
    {% else %}
    {{ num('LR7', step%in0_d2) }}
    ADD {{ lane }} {{ lane }} LR7 ;;
    {% endif %}
    BLT.S {{ lane }} {{ cr.in0_d2 }} {{ tag }} ;;
    SUB {{ lane }} {{ lane }} {{ cr.in0_d2 }} ; ADD {{ base }} {{ base }} {{ cr.a_headstep }} ;;
{{ tag }}:
    {% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR3 CR0 ; SET LR10 CR0 ;;
    SET LR9 CR0 ; DEC LR3 1 ;;
    {# RHS view selects the middle projection of the stored Q/K/V axis. #}
    {{ num('LR5', (in1_d2//3)*btiles) }}
    {{ num('LR14', out0_d0) }}
group:
    {{ num('LR13', out0_d1) }}
head:
    SET LR4 LR10 ; SET LR6 LR9 ;;
    {{ num('LR8', m) }}
row:
    SET LR15 LR6 ; SET LR11 LR5 ; SET LR12 {{ cr.ntiles }} ;;
    INC.MODP2 LR15 CR0 7 ;;
tile:
    SET LR1 LR4 ; SET LR2 LR11 ; SET LR7 {{ cr.k }} ;;
    {% if in0_d2 > 128 %}
    SET LR7 LR6 ;
    INC LR0 127 ;;
    INC LR0 1 ;;
a_tile:
    BLT.S LR7 LR0 a_tile_done ;;
    DEC LR7 128 ; INC LR1 1 ; B a_tile ;;
a_tile_done:
    SET LR0 CR0 ; SET LR7 {{ cr.k }} ;;
    {% endif %}
    SUB LR1 LR1 {{ cr.atiles }} ; SUB LR2 LR2 {{ cr.btiles }} ; DEC LR7 1 ;;
    {{ load_pair() }}
    {% if k > 1 %}
    {{ mac(true) }} LD.MULT R0 LR1 {{ cr.in0 }} ; ADD LR1 LR1 {{ cr.atiles }} ; DEC LR7 1 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ; ADD LR2 LR2 {{ cr.btiles }} ;;
    {% if k > 2 %}
reduce:
    {{ mac(false) }} LD.MULT R0 LR1 {{ cr.in0 }} ; ADD LR1 LR1 {{ cr.atiles }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ; ADD LR2 LR2 {{ cr.btiles }} ; DEC LR7 1 ; BNE LR7 CR1 reduce ;;
    {% endif %}
    {% endif %}
    {{ mac(k == 1) }} INC LR3 1 ;;
    {% if n > 128 %}
    BEQ LR12 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR11 1 ; DEC LR12 1 ; B tile ;;
last_tile:
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; DEC LR8 1 ; BEQ LR8 CR1 row_done ;;
    {{ advance('LR6', 'LR4', out0_d1, 'next_row') }}
    B row ;;
row_done:
    {{ advance('LR9', 'LR10', 1, 'next_head') }}
    {% if k*btiles <= 127 %}
    INC LR5 {{ k*btiles }} ;
    {% else %}
    {{ num('LR7', k*btiles) }}
    ADD LR5 LR5 LR7 ;
    {% endif %}
    DEC LR13 1 ; BNE LR13 CR1 head ;;
    {{ num('LR7', (in0_d1-out0_d1//in0_d2)*headstep) }}
    ADD LR10 LR10 LR7 ; SET LR9 CR0 ; ADD LR5 LR5 {{ cr.b_groupskip }} ;;
    DEC LR14 1 ; BNE LR14 CR1 group ;;
    HALT ;;
