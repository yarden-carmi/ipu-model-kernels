{% macro store(ptr) -%}
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} {{ ptr }}
{%- endmacro %}
{% macro packed(next) %}
    # Each packed row holds 64 positions for both batches. Reuse the
    # two resident rows for both parities before fetching the next pair.
    MULT.RC.VV LR5 R0 0 LR5 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 on off LR5 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR6 ; INC LR0 1 ;;
    MULT.RC.VV LR6 R0 0 LR5 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 on off LR7 ; {{ store('LR2') }} ; INC LR2 1 ;;
    MULT.RC.VV LR5 R0 0 LR5 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 on_inv off LR5 ;;
    MULT.RC.VV LR6 R0 0 LR5 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 on_inv off LR7 ; {{ store('LR3') }} ; INC LR3 1 {% if next %}; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR5 ; INC LR0 1 ; BLT.S LR0 {{ cr.packed_last }} packed_loop {% else %}; LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR5 {% endif %};;
{% endmacro %}
{% macro copy_row(ptr) -%}
MULT.RC.VE LR5 CR1 0 LR5 {{ cr.ds_full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; {{ store(ptr) }} ; INC {{ ptr }} 1
{%- endmacro %}
{% macro copy(ptr, label, limit, preload_next) %}
{% if in1_d2 * ((in1_d1 + 127) // 128) > 1 %}
{{ label }}:
    {{ copy_row(ptr) }} ; LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR5 ; INC LR1 1 ; BLT.S LR1 {{ limit }} {{ label }} ;;
{% endif %}
    {{ copy_row(ptr) }} {% if preload_next %}; LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR5 ; INC LR1 1 {% endif %};;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR1 CR0 ; LD.MULT R0 LR5 {{ cr.coeff }} ;;
    SET LR2 CR0 ; SET LR3 {{ cr.out_stride }} ; SET LR6 {{ cr.slot1 }} ;;
    DEC LR2 1 ; DEC LR3 1 ; SET LR7 {{ cr.upper_half }} ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR5 ;;
{% if in0_d2 * (in0_d1 // 128) > 1 %}
packed_loop:
{{ packed(true) }}
{% endif %}
packed_final:
{{ packed(false) }}
{{ copy('LR2', 'copy_even', cr.last_even_copy, true) }}
{{ copy('LR3', 'copy_odd', cr.last_odd_copy, false) }}
    HALT ;;
