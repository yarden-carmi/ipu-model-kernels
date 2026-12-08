{# Split the raw storage rows into strips so each view gather can extract
   four source values at once without mixing source row scales. #}
{% macro step(reg, n) %}
{% for i in range(n // 255) %}
    INC {{ reg }} 255 ;;
{% endfor %}
{% if n % 255 %}
    INC {{ reg }} {{ n % 255 }} ;;
{% endif %}
{% endmacro %}
{% set slots = ['LR0', 'LR3', 'LR10', 'LR11'] %}
{% macro pack(k, g) %}
    MULT.RC.VE {{ slots[k] }} CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 {% if k or g %}; ADDBI LRD6 8 {% endif %} {% if k == 0 and g %}; ADDBI LRD4 8 {% endif %} ;;
{% endmacro %}
{% macro stage() %}
    SET LR6 {{ cr.consecutive }} ; SET LR7 LR15 ;;
{% for g in range(4) %}
{% for k in range(4) %}
    {{ pack(k, g) }}
{% endfor %}
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.tile }} LR8 ; ADDBI LRD4 8 ;;
    INC LR8 1 ;;
{% endmacro %}

{% macro phase(p) %}
    SET LR8 CR0 ; SET LR11 LR2 ;;
    {{ step('LR11', p * (out0_d2 // 128)) }}
phase{{ p }}:
    SET LR10 CR0 ;;
token{{ p }}:
    SET LR5 {{ cr.stride8 }} ; SET LR7 {{ cr.spaced_dst }} ; SET LR12 LR8 ;;
    ADDB LRD4 LR10 ; SET LR3 CR0 ; LD.MULT R0 LR12 {{ cr.tile }} ;;
feature{{ p }}:
{% for j in range(8) %}
{% set s = (j * in0_d1 + p) % 32 %}
{% set prev = ((j - 1) * in0_d1 + p) % 32 if j else 0 %}
{% set shift = (s // 8) * 32 + s % 8 - (prev // 8) * 32 - prev % 8 %}
{% set delta = ((j + 1) * in0_d1 + p) // 32 - (j * in0_d1 + p) // 32 %}
{% if delta > 255 %}
    {{ step('LR12', delta - 1) }}
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 4 ; ADDBI LRD4 {{ shift }} ; {% if j %} ADDBI LRD6 1 ; {% endif %} {% if delta %} INC LR12 {{ delta if delta <= 255 else 1 }} ; {% endif %} LD.MULT R0 LR12 {{ cr.tile }} ;;
{% endfor %}
    ADDBI LRD4 {{ -((((7 * in0_d1 + p) % 32) // 8) * 32 + (7 * in0_d1 + p) % 8) }} ; ADDBI LRD6 1 ; INC LR3 1 ; BLT.S LR3 LR14 feature{{ p }} ;;
    LD.MULT R0 LR11 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ;;
    ADD LR11 LR11 {{ cr.width }}.L ; INC LR10 1 ; BLT.S LR10 LR14 token{{ p }} ;;
    INC LR8 1 ; ADD LR11 LR11 {{ cr.phase_skip }}.L ;;
    BLT.S LR11 LR13 phase{{ p }} ;;
{% endmacro %}

    INC LR14 3 ; SET LR9 {{ cr.quarter }}.L ;;
chunk:
    SET LR8 CR0 ; SET LR3 CR0 ;;
    INC LR3 128 ;;
    SET LR10 LR3 ;;
    INC LR10 128 ;;
    SET LR11 LR10 ;;
    INC LR11 128 ;;
source_row:
    SET LR4 {{ cr.consecutive }} ; SET LR5 LR15 ; SET LR12 LR1 ; LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR0 ;;
{% for k in range(1, 4) %}
    ADD LR12 LR12 {{ cr.quarter }}.L ; LD.MULT.CYCLIC LR12 {{ cr.in0 }} {{ slots[k] }} ;;
{% endfor %}
{% for strip in range(4) %}
    {{ stage() }}
{% endfor %}
    INC LR1 1 ;;
    BLT.S LR1 LR9 source_row ;;
{% for p in range(0, [32, in0_d1] | min, 4) %}
    {{ phase(p) }}
{% endfor %}
    INC LR2 1 ;;
    BGE.S LR2 {{ cr.width }}.L finish ;;
{% for i in range(3) %}
    ADD LR1 LR1 {{ cr.quarter }}.L ;;
{% endfor %}
    ADD LR9 LR1 {{ cr.quarter }}.L ; B chunk ;;
finish:
{% if out0_d1 % 256 %}
    SET LR11 LR13 ; SET LR6 LR13 ;;
    {{ step('LR6', (255 - (out0_d1 - 1) % 256) * (out0_d2 // 128) - 1) }}
pad:
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ;;
    INC LR11 1 ;;
    BLE.S LR11 LR6 pad ;;
{% endif %}
    HALT ;;
