{# Stream in0 in storage order: the view makes batch the innermost index.
   LR1 is the output/in1 row; LR2 is the in0 row. #}
{% set span = out0_d0 * out0_d1 %}
{% set dense = in0_d1 * in0_d2 % 128 == 0 %}
{% set aligned = dense and span % 128 == 0 %}
{% set subrow = dense and span < 128 and 128 % span == 0 and span % 16 == 0 %}
{% macro store(mask) -%}
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
{%- endmacro %}
{% macro add(mask, tag, n, prefetch=false) %}
{% if aligned %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in1 }} ; INC LR2 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; {{ store(mask) }} {% if prefetch %}; LD.MULT R0 LR2 {{ cr.in0 }}{% endif %} ;;
{% elif subrow %}
    MULT.RC.VE LR3 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; {{ store(mask) }} ; INC.MODP2 LR3 LR4 7 ;;
    BNE LR3 CR0 reuse ;;
    INC LR2 1 ;;
reuse:
{% else %}
{# Arbitrary offsets may fall outside the cyclic window's legal starts.
   Keep the current storage row resident until the cursor reaches padding
   or the end of the row. R1 holds the aligned second operand. #}
    SET LR5 CR0 ; INC LR1 1 ; LD.MULT R1 LR1 {{ cr.in1 }} ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
gather_{{ tag }}:
    MULT.EE LR3 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.one_lane }}.L ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.storage_span }} same_batch_{{ tag }} ; INC LR3 1 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; INC LR2 1 ; B reload_{{ tag }} ;;
same_batch_{{ tag }}:
    BLT.S LR3 {{ cr.row_width }} next_{{ tag }} ;;
    SET LR3 CR0 ; INC LR2 1 ;;
reload_{{ tag }}:
    INC LR5 1 ; BGE.S LR5 {{ n }} store_{{ tag }} ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; B gather_{{ tag }} ;;
next_{{ tag }}:
    INC LR5 1 ; BLT.S LR5 {{ n }} gather_{{ tag }} ;;
store_{{ tag }}:
    MULT.VE LR7 CR1 0 LR0 {{ mask }} {{ cr.qf_in1 }}.L ; ACC.ADD ; {{ store(mask) }} ;;
{% endif %}
{% endmacro %}

{# Stores see the pointer after its increment. #}
    DEC LR1 1 ;;
    SET LR8 CR0 ;;
{% if subrow %}
    INC LR4 {{ span }} ;;
{% elif not aligned %}
    INC LR7 128 ;;
{% endif %}
x_loop:
{% if out0_d1 > 256 %}
    SET LR10 CR0 ;;
full_rows:
{% if aligned %}
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% endif %}
    {{ add('CR15.L', 'full', cr.full_last) }}
    INC LR10 1 ; BLT.S LR10 LR14 full_rows ;;
{% endif %}
{% set active = ((out0_d1 - 1) % 256 + 1) * out0_d0 %}
{% set full_before_tail = (active - 1) // 128 %}
{% set padding = 2 * out0_d0 - (active + 127) // 128 %}
{% if aligned and full_before_tail <= 32 %}
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% for i in range(full_before_tail) %}
    {{ add('CR15.L', 'active', cr.full_last, true) }}
{% endfor %}
{% else %}
{% if active > 128 %}
    SET LR10 CR0 ;;
active_rows:
{% if aligned %}
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% endif %}
    {{ add('CR15.L', 'active', cr.full_last) }}
    INC LR10 1 ; BLT.S LR10 LR12 active_rows ;;
{% endif %}
{% if aligned %}
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% elif subrow %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% endif %}
{% endif %}
    {{ add(cr.tail ~ '.L', 'tail', 'LR11') }}
{% if padding > 0 and padding <= 32 %}
{% for i in range(padding) %}
    INC LR1 1 ; {{ store(cr.empty ~ '.L') }} {% if loop.last %}; INC LR8 1 ; BLT.S LR8 {{ cr.xlast }} x_loop{% endif %} ;;
{% endfor %}
{% else %}
{% if padding > 32 %}
    SET LR10 CR0 ;;
zero_rows:
    INC LR1 1 ; {{ store(cr.empty ~ '.L') }} ; INC LR10 1 ; BLT.S LR10 LR13 zero_rows ;;
{% endif %}
    INC LR8 1 ; BLT.S LR8 {{ cr.xlast }} x_loop ;;
{% endif %}
    HALT ;;
