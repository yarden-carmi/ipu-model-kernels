{% macro mac(idx, scalar, acc='ACC.ADD') -%}
    MULT.RC.VE {{ idx }} {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; {{ acc }}
{%- endmacro %}
{% macro store(ds) -%}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3
{%- endmacro %}
{% if packed %}
{# Keep bias and two primary weight vectors in slots 0–1; stream groups
   of up to three more through slots 2–3. After a primary vector's last
   use, its slot can hold a residual. Retain input channel 0 in R1. #}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR12 CR0 ;;
    INC LR6 80 ; INC LR7 160 ; INC LR8 128 ;;
    INC LR8 128 ; INC LR12 128 ;;
    SET LR9 LR8 ; SET LR10 LR8 ; SET LR11 LR8 ;;
    INC LR9 80 ; INC LR10 160 ; INC LR11 128 ;;
    LD.MULT.CYCLIC LR0 {{ cr.coeff }} LR0 ; SET LR5 CR1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.coeff }} LR12 ; SET LR14 {{ cr.width }} ;;
    DEC LR14 1 ; SET LR12 CR1 ;;
    INC LR12 1 ;;
column:
    LD.MULT R1 LR2 {{ cr.in0 }} ; SET LR1 CR0 ; SET LR13 CR0 ;;
    SUB LR3 LR2 {{ cr.width }} ; SET LR4 LR2 ; INC LR13 128 ;;
pixel:
    {{ mac('LR0', 'CR1', 'ACC.ADD.FIRST') }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; ADD LR4 LR4 {{ cr.pitch }} ; ADD LR3 LR3 {{ cr.width }} ; SET LR5 LR12 ;;
    {{ mac('LR6', 'LR15') }} ; SET LR15 LR13 ; INC LR13 1 ; LD.MULT.CYCLIC LR5 {{ cr.coeff }} LR8 ;;
    {{ mac('LR8', 'LR15') }} ; LD.MULT.CYCLIC LR5 {{ cr.coeff }} LR8 ; INC LR5 1 ;;
    {% for ch in range(1, k) %}
    {% set phase = (ch + 1) % 3 %}
    {% if ch > 2 and phase == 0 %}
    LD.MULT.CYCLIC LR5 {{ cr.coeff }} LR8 ; INC LR5 1 ;;
    {% elif ch >= 2 and phase == 1 %}
    LD.MULT.CYCLIC LR5 {{ cr.coeff }} LR11 ; INC LR5 1 ;;
    {% endif %}
    {% set residual = 'LR11' if ch >= 2 and phase == 0 else 'LR8' %}
    {% set coarse = 'LR7' if ch == 1 else ['LR8','LR9','LR10'][phase] %}
    {% set split = ch == k - 1 or (ch % 2 == 0 and ch != 2) %}
    {% if split and ch != 1 %}
    {{ mac(coarse, 'LR1') }} ; LD.MULT.CYCLIC LR5 {{ cr.coeff }} {{ residual }} ; INC LR5 1 ;;
    {% elif split %}
    {{ mac(coarse, 'LR1') }} ;;
    {% endif %}
    {{ mac(residual if split else coarse, 'LR15' if loop.last else 'LR1') }}
    {% if loop.last %}
    ; {{ store(cr.last) }} ; SET LR15 LR1 ; INC LR1 1 ; SET LR4 LR2 ; BLT.S LR1 {{ cr.height }} pixel ;;
    {% else %}
    ; LD.MULT R0 LR4 {{ cr.in0 }} ; ADD LR4 LR4 {{ cr.pitch }} ;;
    {% endif %}
    {% endfor %}
    INC LR2 1 ; BLT.S LR2 LR14 column ;;
    HALT ;;
{% elif m == 1 and n <= 128 and k <= 32 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.coeff }} LR0 ; SET LR8 CR0 ; DEC LR1 1 ;;
    {{ mac('LR0', 'CR1', 'ACC.ADD.FIRST') }} ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ;;
    {% for ch in range(k) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ;;
    {{ mac('LR0', 'LR0') }}{% if not loop.last %} ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1{% else %} ; {{ store(cr.last) }}{% endif %} ;;
    {% endfor %}
    HALT ;;
{% else %}
{# Generic path: walk columns inside each spatial lane and advance the
   source row group whenever the lane wraps. Each output tile is separate. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR11 CR0 ;;
    DEC LR3 1 ;;
spatial:
    SET LR8 CR0 ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ;;
tile:
    SUB LR5 LR2 {{ cr.pitch }} ; SET LR7 CR0 ;;
    {{ mac('LR0', 'CR1', 'ACC.ADD.FIRST') }} ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ;;
channel:
    LD.MULT R0 LR5 {{ cr.in0 }} ; ADD LR5 LR5 {{ cr.pitch }} ; INC LR7 1 ;;
    {{ mac('LR0', 'LR1') }} ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ; BLT.S LR7 {{ cr.k }} channel ;;
    BLT.S LR6 {{ cr.full_tiles }} store_full ;;
    {{ store(cr.last) }} ; INC LR3 1 ; INC LR4 1 ; INC LR11 1 ;;
    BLT.S LR4 {{ cr.m }} advance ;;
    HALT ;;
advance:
    INC LR2 1 ; BLT.S LR11 {{ cr.width }} spatial ;;
    SUB LR2 LR2 {{ cr.width }} ; SET LR11 CR0 ; INC LR1 1 ;;
    {% if in0_d2 > 128 %}
    SET LR12 CR1 ; INC LR12 127 ;;
    BLT.S LR1 LR12 spatial ;;
    SET LR1 CR0 ; ADD LR2 LR2 {{ cr.width }} ;;
    {% endif %}
    BNE CR1 CR0 spatial ;;
store_full:
    {{ store(cr.full) }} ; INC LR3 1 ; INC LR6 1 ; BNE CR1 CR0 tile ;;
{% endif %}
