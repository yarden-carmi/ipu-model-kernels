{# Keep each pair of packed source rows resident until a tap crosses a
   physical row boundary. Only the four lane offsets advance per pixel. #}
{% macro pixel(repeat, y, s, fasta=false, fastb=false) %}
{% if fasta %}
    MULT.RC.VE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR3 {{ cr.two }}.L ; INC LR3 1 ; INC LR7 2 ; INC LR13 2 ;;
{% else %}
    MULT.EE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR3 {{ cr.one }}.L ; INC LR3 1 ; INC LR7 2 ; INC LR13 2 ;;
    MULT.EE LR5 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR3 {{ cr.one }}.L ; INC LR4 2 ;;
{% endif %}
{% if fastb %}
    MULT.RC.VE LR13 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR3 {{ cr.two }}.L ; INC LR5 2 ; INC LR6 2{% if fasta %} ; INC LR4 2{% endif %}{% if repeat %} ; INC LR8 1 ; BLT.S LR8 LR9 span_{{ y }}_{{ s }}{% endif %} ;;
{% else %}
    MULT.EE LR6 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR3 {{ cr.one }}.L ; INC LR5 2{% if fasta %} ; INC LR4 2{% endif %} ;;
    MULT.EE LR7 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR3 {{ cr.one }}.L ; INC LR6 2{% if repeat %} ; INC LR8 1 ; BLT.S LR8 LR9 span_{{ y }}_{{ s }}{% endif %} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR10 CR0 ; SET LR12 CR0 ;;
group:
{% for y in range(2) %}
    SET LR3 CR0 ;;
    DEC LR3 1 ;;
{% set start = 2 * y * in0_d3 %}
{# Even source offsets never split the two horizontal taps of a window.
   Each span ends at the next boundary in either of its source rows. #}
{% for s in range(out0_d3) if s == 0 or (start + 2*s) % 128 == 0 or (start + in0_d3 + 2*s) % 128 == 0 %}
{% set a = start + 2*s %}
{% set b = a + in0_d3 %}
{% set n = [out0_d3-s, (128-a%128)//2, (128-b%128)//2] | min %}
    SET LR1 LR12 ; SET LR2 LR12 ; SET LR4 CR0 ;;
    INC LR1 {{ a//128 }} ; INC LR2 {{ b//128 }} ; INC LR4 {{ a%128 }} ;;
    SET LR5 LR4 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR5 1 ; INC LR6 {{ 128+b%128 }} ; INC LR7 {{ 127+b%128 }} ;;
    SET LR13 CR0 ; SET LR14 CR0 ;;
    INC LR13 {{ 126+b%128 }} ; INC LR14 128 ;;
{% if s == 0 or a % 128 == 0 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% endif %}
{% if s == 0 or b % 128 == 0 %}
    LD.MULT R1 LR2 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR14 ;;
{% endif %}
{% if in0_d3 <= 112 %}
{% for block in range(0, n, 32) %}
{% for i in range([32, n-block] | min) %}
{{ pixel(false, y, s, (a + 2*(block+i)) % 16 <= 2 or (a + 2*(block+i)) % 16 >= 14, (b + 2*(block+i)) % 16 <= 2 or (b + 2*(block+i)) % 16 >= 14) }}
{% endfor %}
{% endfor %}
{% else %}
    SET LR8 CR0 ; SET LR9 CR0 ;;
    INC LR9 {{ n-1 }} ;;
span_{{ y }}_{{ s }}:
{{ pixel(true, y, s) }}
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ;;
{% endfor %}
    ADD LR12 LR12 {{ cr.group_rows }} ; BLT.S LR10 {{ cr.rows }} group ;;
    HALT ;;
