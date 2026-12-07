{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set ib = (in0_d1 + 127) // 128 %}
{% set ob = (out0_d1 + 127) // 128 %}
{% macro step(r,n) %}
{% for i in range(0,n|abs,255) %}
 {{ 'INC' if n > 0 else 'DEC' }} {{ r }} {{ [255,(n|abs)-i]|min }} ;;
{% endfor %}
{% endmacro %}
{% macro block(b) %}
 LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 ;;
 MULT.RC.VE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 ;;
 MULT.RC.VE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; SET LR6 LR2 ; SET LR4 LR12 ; SET LR11 CR0 ;;
ky_{{b}}:
 SET LR7 LR3 ; SET LR9 LR4 ; SET LR13 CR0 ;;
kx_{{b}}:
 {% if padding %}
 BLT.S LR6 CR0 skip_{{b}} ;;
 BGE.S LR6 {{ cr.in0_d2 }} skip_{{b}} ;;
 BLT.S LR7 CR0 skip_{{b}} ;;
 BGE.S LR7 {{ cr.in0_d3 }} skip_{{b}} ;;
 {% endif %}
 {% for c in range(ib) %}
 SET LR8 CR0 ; SET LR15 CR0 ; LD.MULT R0 LR9 {{ cr.in0 }} ;;
 {% if [128,in0_d1-c*128]|min > 1 %}INC LR15 {{ [128,in0_d1-c*128]|min - 1 }} ;{% endif %} LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 ; DEC LR8 1 ;;
mac_{{b}}_{{c}}:
 MULT.RC.VE LR14 LR8 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 ; INC LR8 1 ;;
 MULT.RC.VE LR14 LR8 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 ; BLT.S LR8 LR15 mac_{{b}}_{{c}} ;;
 DEC LR5 1 {% if not loop.last %}; INC LR9 1{% endif %} ;;
 {% endfor %}
 {{ step('LR9',1-ib) }}
 {% if padding %}
 B tap_end_{{b}} ;;
skip_{{b}}:
 {{ step('LR5',2*in0_d1) }}
tap_end_{{b}}:
 {% endif %}
 {% if kw > 1 %}
 INC LR7 1 ; INC LR13 1 ; INC LR9 {{ ib }} ; BLT.S LR13 {{ cr.kx_last }} kx_{{b}} ;;
 {% endif %}
 {% if kh > 1 %}
 INC LR6 1 ; INC LR11 1 ; ADD LR4 LR4 {{ cr.row_step }} ; BLT.S LR11 {{ cr.ky_last }} ky_{{b}} ;;
 {% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail ~ '.L' if b == ob-1 else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR12 CR0 ; SET LR14 CR0 ; DEC LR1 1 ;;
 {{ step('LR2',-padding) }}
 {{ step('LR12',-padding*(in0_d3+1)*ib) }}
out_y:
 SET LR3 CR0 ; SET LR10 CR0 ;;
 {{ step('LR3',-padding) }}
out_x:
 SET LR5 CR0 ;;
 DEC LR5 1 ;;
 {% for b in range(ob) %}{{ block(b) }}{% endfor %}
 INC LR10 1 ; INC LR3 {{ stride }} ; INC LR12 {{ stride*ib }} ; BLT.S LR10 {{ cr.x_last }} out_x ;;
 {{ step('LR12',stride*ib*(in0_d3-out0_d3)) }}
 INC LR2 {{ stride }} ; BLT.S LR2 {{ cr.y_last }} out_y ;;
 HALT ;;
