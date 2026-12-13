{# The interleaved view selects even or odd time lanes. Because the
   cache length is odd, the selected parity flips at the plane seam. #}
{% set half = out0_d2 // 256 %}
{% macro store(ptr) -%}
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} {{ ptr }}
{%- endmacro %}
{% macro stride(parity, offset) -%}
MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in2 }}.L ; ACC.STRIDE 64 {{ parity }} off {{ offset }}
{%- endmacro %}
{% macro sum_tail(channel='LR0', advance=false) %}
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ; LD.MULT R0 {{ channel }} {{ cr.in1 }} ;;
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR7 {{ cr.one }}.L ; {{ store('LR2') }} {% if advance %}; INC LR8 {{ 2 * half }}{% endif %} ;;
{% endmacro %}
{% macro aligned(parity, tail, finish, first_pass=false) %}
{% for chunk in range(half) %}
    {{ stride(parity, 'LR0') }} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in2 }} {% if loop.first %}; ADD LR3 LR2 {{ cr.replica }} {% if first_pass %}; ADD LR14 LR8 {{ cr.replica }}{% endif %}{% endif %} ;;
    {{ stride(parity, 'LR10') }} ; INC LR2 1 ; INC LR3 1 {% if not loop.last %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in2 }} ; {{ store('LR2') }}{% elif tail == 'sum' %}; LD.MULT R0 LR0 {{ cr.in0 }}{% elif tail == 'seam' %}; LD.MULT R0 LR14 {{ cr.in2 }}{% else %}; {{ store('LR2') }}{% endif %} ;;
{% if loop.last and tail == 'sum' %}
    {{ sum_tail() }}
{% elif loop.last and tail == 'seam' %}
    MULT.EE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in2 }}.L ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ; {{ store('LR2') }} ;;
{% endif %}
    {{ store('LR3') }} {% if loop.last %}{{ finish }}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro shifted(slot, dest) -%}
MULT.RC.VE {{ slot }} CR1 0 LR0 CR15.L {{ cr.qf_in2 }}.L ; ACC.STRIDE 64 on off {{ dest }}
{%- endmacro %}
    INC LR7 127 ; INC LR10 2 ; INC LR11 128 ;;
    INC LR12 2 ; INC LR13 130 ; DEC LR2 1 ; LD.MULT R0 LR1 {{ cr.in2 }} ;;
feature:
    {{ aligned('on', 'none', '; SET LR1 LR14 ; LD.MULT R0 LR1 ' ~ cr.in2, true) }}
    {{ aligned('on_inv', 'sum', '; SET LR9 LR2 ; ADD LR2 LR3 ' ~ cr.minus_chunks ~ ' ; SET LR1 LR8 ; LD.MULT R0 LR1 ' ~ cr.in2) }}
    {{ aligned('on_inv', 'seam', '; SET LR1 LR14 ; LD.MULT.CYCLIC LR1 ' ~ cr.in2 ~ ' LR0') }}
{# Keep the next two source rows in the cyclic buffer. The +2 windows
   start at the second even lane and borrow one even lane from the next row. #}
    ADD LR14 LR15 LR12 ; ADD LR6 LR5 LR12 ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in2 }} LR11 ;;
{% set starts = ['LR12', 'LR13', 'LR14', 'LR6'] %}
{% set slots = ['LR0', 'LR11', 'LR15', 'LR5'] %}
{% for chunk in range(half) %}
    {{ shifted(starts[(2 * chunk) % 4], 'LR0') }} {% if not loop.last %}; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in2 }} {{ slots[(2 * chunk + 2) % 4] }}{% endif %} ;;
    {{ shifted(starts[(2 * chunk + 1) % 4], 'LR10') }} ; INC LR2 1 ; INC LR3 1 {% if not loop.last %}; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in2 }} {{ slots[(2 * chunk + 3) % 4] }} ; {{ store('LR2') }}{% else %}; SET LR1 CR1 ; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} ;;
{% if loop.last %}
    {{ sum_tail('LR1', true) }}
    # The replica store also prefetches the next feature's first history row.
    {{ store('LR3') }} ; SET LR2 LR9 ; SET LR1 LR8 ; INC LR4 1 ; LD.MULT R0 LR1 {{ cr.in2 }} ; BLT.S LR4 {{ cr.features_last }} feature ;;
{% else %}
    {{ store('LR3') }} ;;
{% endif %}
{% endfor %}
    HALT ;;
