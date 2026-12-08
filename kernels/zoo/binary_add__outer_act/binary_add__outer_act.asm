{# Both inputs and the output share channel-lane rows. Load each operand
   with its own QF; the activation is applied by the output store. #}
{% macro row(store, branch='', counter='', preload=true) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ store }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 {% if counter %}; INC {{ counter }} 1{% endif %}{% if preload %} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }}{% endif %}{% if branch %} ; {{ branch }}{% endif %} ;;
{% endmacro %}
    SET LR6 {{ cr.store_start }} ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% if out0_d1 > 128 and out0_d1 % 128 != 0 %}
pixel:
    SET LR8 0 ;;
full:
    {{ row(cr.mask, 'BLT.S LR8 ' ~ cr.full_bound ~ ' full', 'LR8') }}
    {{ row(cr.tail_mask, 'BLT.S LR9 ' ~ cr.pixel_bound ~ ' pixel', 'LR9') }}
{% else %}
{% if out0_d0 * out0_d2 * out0_d3 * ((out0_d1 + 127) // 128) > 1 %}
loop:
    {{ row(cr.store_mask, 'BLT.S LR5 ' ~ cr.loop_bound ~ ' loop') }}
{% endif %}
    {{ row(cr.store_mask, preload=false) }}
{% endif %}
    HALT ;;
