{% macro mac(src, op='ACC.ADD') -%}
MULT.RC.VE LR0 {{ src }} 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; {{ op }}
{%- endmacro %}
{% macro weight() -%}
LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1
{%- endmacro %}
{% macro input() -%}
LD.MULT R0 LR5 {{ cr.in0 }} ; ADD LR5 LR5 {{ cr.pitch }}
{%- endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR2 {{ cr.start_row }} ;;
    SET LR1 {{ cr.start_lane }} ; SET LR11 CR0 ; DEC LR3 1 ;;
    SET LR4 CR0 ;;
    INC LR4 64 ;;
row:
    SET LR8 CR0 ; SET LR6 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.coeff }} LR0 ;;
tile:
    {{ mac('CR1', 'ACC.ADD.FIRST') }} ; {{ weight() }} ; SUB LR5 LR2 {{ cr.pitch }} ;;
{% if k <= 32 %}
    {{ input() }} ;;
{% for channel in range(k) %}
{% if (k > 16 and not (k == 24 and m > 1)) or channel < (12 if k == 24 and m > 1 else (k if m > 1 else 8)) %}
    {{ mac('LR1') }} ; {{ weight() }} ;;
{% endif %}
    {{ mac('LR1') }} {% if not loop.last %}; {{ input() }} ;;
    {{ weight() }} {% else %}; INC LR8 1 {% endif %};;
{% endfor %}
{% else %}
    {{ input() }} ; SET LR10 {{ cr.k }} ;;
channel:
    {{ mac('LR1') }} ; {{ weight() }} ;;
    {{ mac('LR1') }} ; {{ weight() }} ; DEC LR10 1 ; BNE LR10 CR1 next_input ;;
    B store ;;
next_input:
    {{ input() }} ; B channel ;;
{% endif %}
store:
{% if n > 128 %}
    BLT.S LR6 {{ cr.last }} store_full ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR11 1 ; INC LR1 {{ in0_d0 }} ; BLT.S LR11 {{ cr.row_count }} advance ;;
    HALT ;;
advance:
    {% if in0_d0 == 1 %}BLT.S LR1 LR4 row ;; SET LR1 CR0 ; INC LR2 1 ; B row ;;{% else %}SET LR1 CR0 ; INC LR2 {{ (in0_d0 * 64 + 127) // 128 }} ; B row ;;{% endif %}
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; B tile ;;
