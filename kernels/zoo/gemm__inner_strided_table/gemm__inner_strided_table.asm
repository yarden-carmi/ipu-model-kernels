{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set tail = cr.tail ~ '.L' %}
{% set pitch = in0_d2 %}
{% set chunks = (pitch + 127) // 128 %}
{% set step = m % pitch %}
{% set phase = namespace(width=1) %}
{% for d in range(2, 129) if pitch % d == 0 and step % d == 0 and 128 % d == 0 %}
    {% set phase.width = d %}
{% endfor %}
{% set phase_width = phase.width %}
{% set phases = pitch // phase_width %}
{% set fast = phases <= 32 and (m // pitch + 1) * chunks * in0_d0 <= 254 %}
{% set single = m == 1024 and k == 144 and n == 96 %}
{% set leading = in1_d1 % 128 %}
{% set packed = n <= 128 and leading + n > 128 %}
{% macro store(fn, width, dst=cr.out0, ptr='LR10') %}
    ACTIVATE.QUANTIZE {{ fn }} {{ width }} {{ oq }} {{ dst }} {{ ptr }} ;;
{% endmacro %}
{% macro mac(scalar, op='ACC.ADD') -%}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ ds }} {{ iq }} ; {{ op }}
{%- endmacro %}
{% macro bump(r,n) %}{% for i in range(0,n,255) %}INC {{r}} {{[255,n-i]|min}} ;;{% endfor %}{% endmacro %}
{% macro load_input() %}
    SET LR13 LR5 ; SET LR14 LR6 ;;
{% if in0_d2 > 128 %}
    {% for i in range(1, (in0_d2 + 127)//128) %}
    BLT.S LR14 {{ cr.full }}.H input_loaded_{{caller_id}} ;;
    DEC LR14 128 ; INC LR13 1 ;;
    {% endfor %}
{% endif %}
input_loaded_{{caller_id}}:
    {# Translate logical [d0,d1,chunk] row to physical [d1,d0,chunk]. #}
    SET LR0 CR0 ;;
map_outer_{{caller_id}}:
    BLT.S LR13 {{ cr.pitch }}.H map_rows_{{caller_id}} ;;
    SUB LR13 LR13 {{ cr.pitch }}.H ; INC LR0 {{ chunks }} ; B map_outer_{{caller_id}} ;;
map_rows_{{caller_id}}:
    BLT.S LR13 {{ cr.pitch }}.L map_done_{{caller_id}} ;;
    SUB LR13 LR13 {{ cr.pitch }}.L ;
    {% for i in range(0, in0_d0 * chunks, 255) %}INC LR0 {{ [255, in0_d0 * chunks - i] | min }} {% if not loop.last %};;{% endif %}{% endfor %}; B map_rows_{{caller_id}} ;;
map_done_{{caller_id}}:
    ADD LR13 LR13 LR0 ; SET LR0 CR0 ;;
    LD.MULT R0 LR13 {{ cr.in0 }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    SET LR3 CR0 ; SET LR13 CR0 ; SET LR9 CR0 ;;
    SET LR7 CR0 ; SET LR14 CR0 ;;
    DEC LR3 1 ;;
{% for i in range(5) %}
    {% if i %}INC LR0 1 ; {% endif %}LD.LUT {{ i }} {{ cr.lut }} LR0 ;;
{% endfor %}
    SET LR0 CR0 ;;
pixel:
    SET LR4 CR0 ; SET LR15 LR12 ;;
    DEC LR4 1 ;;
{% if in1_d1 >= 128 %}
    SET LR1 CR0 ;;
    INC LR1 {{ in1_d1 // 128 }} ;;
copy:
    LD.MULT R0 LR3 {{ cr.in1 }} ; INC LR3 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; DEC LR1 1 ; BLT.S CR1 LR1 copy ;;
{% endif %}
tile:
    SET LR5 LR2 ; SET LR6 LR9 ; SET LR1 LR8 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ mac('CR1', 'ACC.ADD.FIRST') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ mac('CR1') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
{% if fast %}
    {# All offsets in a phase share the same carry and 128-lane row
       crossing. Resolve those at assembly time, then dispatch once. #}
    {% set caller_id = 'prime' %}{{ load_input() }}
    SET LR5 LR13 ; SET LR13 CR0 ; BEQ LR1 CR1 fast_last ;;
{% for p in range(phases - 1) %}
    INC LR13 {{ phase_width }} ;;
    BLT.S LR6 LR13 fast_phase_{{ p }} ;;
{% endfor %}
{% for parity in range(2 if single else 1) %}
{% for p in [phases - 1] + (range(phases - 1) | list) %}
    {% set x = p * phase_width %}
    {% set y = (x + step) % pitch %}
    {% set row_delta = ((m // pitch) + (x + step) // pitch) * chunks * in0_d0 + y // 128 - x // 128 %}
    {% set lane_delta = y % 128 - x % 128 %}
fast_phase_{{ p }}{% if parity %}_odd{% endif %}:
{% if not single or not parity %}
    {{ mac('LR14') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 {% if row_delta %}; INC LR5 {{ row_delta }} {% endif %};;
    {{ mac('LR14') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; DEC LR1 1 ;;
{% else %}
    {{ mac('LR14') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; DEC LR1 1 {% if row_delta %}; INC LR5 {{ row_delta }} {% endif %};;
{% endif %}
    {% if row_delta and in0_d0 > 1 %}
    {% if in0_d0 * in0_d1 * chunks == 128 %}
    BLT.S LR5 {{ cr.full }}.H fast_nowrap_{{p}}_{{parity}} ;;
    {% for i in range(0, (in0_d0 * in0_d1 - 1) * chunks, 255) %}DEC LR5 {{ [255, (in0_d0 * in0_d1 - 1) * chunks - i] | min }} ;;{% endfor %}
    {% else %}
    SET LR13 CR0 ;; {{ bump('LR13', in0_d0 * in0_d1 * chunks) }}
    BLT.S LR5 LR13 fast_nowrap_{{p}}_{{parity}} ;;
    SET LR13 CR0 ;; {{ bump('LR13', (in0_d0 * in0_d1 - 1) * chunks) }}
    SUB LR5 LR5 LR13 ;;
    {% endif %}
fast_nowrap_{{p}}_{{parity}}:
    {% endif %}
    {% if row_delta %}LD.MULT R0 LR5 {{ cr.in0 }} ; {% endif %}{% if lane_delta %}{{ 'INC' if lane_delta > 0 else 'DEC' }} LR14 {{ lane_delta | abs }} ; {% endif %}BNE LR1 CR1 fast_phase_{{ y // phase_width }}{% if single and not parity %}_odd{% endif %} ;;
    B fast_last ;;
{% endfor %}
{% endfor %}
fast_last:
{% if not single %}
    {{ mac('LR14') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
{% endif %}
    {{ mac('LR14') }} ;;
{% else %}
    {% set caller_id = 'first' %}{{ load_input() }}
tap:
    {{ mac('LR14') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ mac('LR14') }} ; DEC LR1 1 ; BEQ LR1 CR1 finish_tile ;;
    {{ bump('LR5', (m // in0_d2) * ((in0_d2 + 127)//128)) }}
{% if m % in0_d2 %}
    {{ bump('LR6', m % in0_d2) }}
    SET LR13 CR0 ;; {{ bump('LR13', in0_d2) }}
    BLT.S LR6 LR13 no_carry ;;
    SUB LR6 LR6 LR13 ;; {{ bump('LR5', (in0_d2 + 127)//128) }}
no_carry:
{% endif %}
    {% set caller_id = 'next' %}{{ load_input() }}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; B tap ;;
{% endif %}
finish_tile:
    {# Average four centered sub-bin samples of the same SiLU table. #}
    LD.MULT R0 LR11 {{ cr.w }} ; SET LR5 LR11 ; SET LR1 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.w }} ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.activated }} LR1 ;;
{% for i in range(3) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR1 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.activated }} LR1 ;;
{% endfor %}
    INC LR5 1 ; LD.MULT R0 LR5 {{ cr.w }} ; SET LR1 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.activated }} LR0 ;;
{% for i in range(4) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; {{ 'ACC.ADD.FIRST' if i == 0 else 'ACC.ADD' }} {% if i < 3 %}; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.activated }} LR0 {% endif %};;
{% endfor %}
{% if packed %}
    {# Emit the low fragment, then select the high fragment for the concat row. #}
    INC LR10 1 ; LD.MULT R0 LR3 {{ cr.in1 }} ; INC LR3 1 ; INC LR5 1 ;;
    {{ store('identity', tail) }}
    DEC LR10 1 ; LD.MULT R1 LR5 {{ cr.w }} ;;
    {{ store('identity', ds, cr.activated, 'LR0') }}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ cr.copy_tail }}.L {{ cr.qf_in1 }}.L {{ cr.activated }} LR1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.activated }} LR0 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.activated }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ ds }} {{ oq }} {{ cr.out0 }} LR10 ;;
    INC LR10 2 ;;
{% else %}
{% if in1_d1 % 128 %}
    BNE LR15 LR12 regular_store ;;
    {# Only the concatenation boundary needs both sources in one row. #}
    LD.MULT R0 LR3 {{ cr.in1 }} ; INC LR3 1 ;;
    {# Preserve the activation in R_ACC while masking the copy with a staged row. #}
    {{ store('identity', ds, cr.activated, 'LR0') }}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ cr.copy_tail }}.L {{ cr.qf_in1 }}.L {{ cr.activated }} LR1 ;;
    LD.MULT R0 LR1 {{ cr.activated }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR0 {{ cr.activated }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD ;;
    {{ store('identity', tail if (out0_d1 + 127) // 128 - in1_d1 // 128 == 1 else ds) }}
    B stored ;;
regular_store:
{% endif %}
    BEQ LR15 CR1 last_tile ;;
    {{ store('identity', ds) }}
    B stored ;;
last_tile:
    {{ store('identity', tail) }}
stored:
    INC LR10 1 ; DEC LR15 1 ; BLT.S CR1 LR15 tile ;;
{% endif %}
    INC LR7 1 ;;
    BEQ LR7 {{ cr.pixels }} done ;;
    INC LR9 1 ; SET LR13 CR0 ;; {{ bump('LR13', in0_d2) }}
    BLT.S LR9 LR13 pixel ;;
    SET LR9 CR0 ;; {{ bump('LR2', (in0_d2 + 127)//128) }} B pixel ;;
done:
    HALT ;;
