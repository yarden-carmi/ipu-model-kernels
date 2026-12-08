{% if in0_d2 != 56 %}
{% set pack = [1, 128 // in0_d2] | max %}
    SET LR4 {{ cr.store_start }} ; SET LR5 {{ cr.store_start }} ; SET LR6 {{ cr.store_start }} ;;
channel_generic:
{% for g in range((out0_d3 + pack - 1) // pack) %}
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
{% for p in range([pack, out0_d3 - g * pack] | min) %}
{% if p == 0 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR5 1 ;;
{% elif (p * in0_d2) % 16 <= 3 or (p * in0_d2) % 16 >= 13 %}
    SET LR1 {{ cr.packed_offset }} ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR5 1 ;;
{% if p > 1 %}
    INC LR1 {{ (p - 1) * in0_d2 }} ;;
{% endif %}
    MULT.RC.VE LR1 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% else %}
    SET LR10 {{ cr.lanes_lo }} ; SET LR11 {{ cr.lanes_hi }} ; SET LR12 {{ cr.lanes_lo }} ;;
    SET LR13 {{ cr.lanes_hi }} ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR5 1 ;;
{% for chunk in range((in0_d2 + 7) // 8) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD10 LRD12 0 {% if chunk == 0 %}; ADDBI LRD10 {{ p * in0_d2 }}{% else %}; ADDBI LRD10 8 ; ADDBI LRD12 8{% endif %} ;;
{% endfor %}
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.store_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ;;
{% endfor %}
{% endfor %}
    INC LR8 1 ; BLT.S LR8 {{ cr.loop_bound }} channel_generic ;;
    HALT ;;
{% else %}
{% set pairs = out0_d3 // 2 %}
{% set groups = pairs + out0_d3 % 2 %}
{% set direct = in0_d2 % 16 <= 3 or in0_d2 % 16 >= 13 %}
{% macro first(last_group=false) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR5 1 {% if not direct %}; SET LR10 {{ cr.lanes_lo }} ; SET LR11 {{ cr.lanes_hi }}{% endif %}{% if last_group %} ; BGE.S LR8 {{ cr.loop_bound }} last_group{% endif %} ;;
{% endmacro %}
{% macro finish(prepare=false, prefetch=false, branch=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.store_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 {% if prepare and not direct %}; SET LR12 {{ cr.lanes_lo }} ; SET LR13 {{ cr.lanes_hi }}{% endif %}{% if prefetch %}; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0{% endif %}{% if branch %}; INC LR8 1 ; BLT.S LR8 {{ cr.loop_bound }} channel{% endif %} ;;
{% endmacro %}
{% macro second() %}
{% if direct %}
    MULT.RC.VE LR1 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR5 1 ;;
{% else %}
    # The packed lane offset is not a legal cyclic window. Gather from the aligned window.
{% for chunk in range((in0_d2 + 7) // 8) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD10 LRD12 0 ; {% if chunk == 0 %}ADDB LRD10 {{ cr.packed_offset }} ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR5 1{% else %}ADDBI LRD10 8 ; ADDBI LRD12 8{% endif %} ;;
{% endfor %}
{% endif %}
{% endmacro %}
    SET LR6 {{ cr.store_start }} ; SET LR4 {{ cr.store_start }} ; SET LR5 {{ cr.store_start }} ;;
{% if direct %}
    SET LR1 {{ cr.packed_offset }} ;;
{% endif %}
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR4 1 ;;
channel:
{% for g in range(groups) %}
    {{ first(g + 1 == groups) }}
{% if g < pairs %}
    {{ finish(true) }}
    {{ second() }}
    {{ finish(false, true, g + 1 == groups) }}
{% else %}
    {{ finish(false, true, true) }}
{% endif %}
{% endfor %}
last_group:
    # On the final channel, drain the pipeline without reading past in0.
{% if groups == pairs %}
    {{ finish(true) }}
    {{ second() }}
{% endif %}
    {{ finish() }}
    HALT ;;
{% endif %}
