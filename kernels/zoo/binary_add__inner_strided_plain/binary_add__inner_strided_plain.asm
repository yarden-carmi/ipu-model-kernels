{% set step = out0_d0 * out0_d1 % in0_d2 %}
{% set width = (in0_d2 + 127) // 128 %}
{% set group = 128 if in0_d2 % 128 == 0 and step % 128 == 0 else
                64 if in0_d2 % 64 == 0 and step % 64 == 0 else
                32 if in0_d2 % 32 == 0 and step % 32 == 0 else
                16 if in0_d2 % 16 == 0 and step % 16 == 0 else
                 8 if in0_d2 % 8 == 0 and step % 8 == 0 else 1 %}
{% set phases = in0_d2 // group %}
{% set periodic = phases <= 32 and in0_d2 <= 256 and
     ((out0_d0 * out0_d1 + in0_d2 - 1) // in0_d2) * width < 255 %}
{% macro delta(reg, n) %}
    {% if n > 0 %} INC {{ reg }} {{ n }} ;
    {% elif n < 0 %} DEC {{ reg }} {{ -n }} ; {% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    SET LR12 CR0 ;;
    INC LR12 128 ;;
plane:
    SET LR2 CR0 ; SET LR11 LR1 ;;
row:
    SET LR5 CR0 ; SET LR6 LR11 ; SET LR7 {{ cr.out0_d2 }} ;;
divide:
    BLT.S LR6 {{ cr.in0_d2 }} chunk ;;
    SUB LR6 LR6 {{ cr.in0_d2 }} ; INC LR5 {{ width }} ; B divide ;;
chunk:
    LD.MULT R0 LR8 {{ cr.in1 }} ; SET LR9 CR0 ; SET LR10 LR7 ; BLT.S LR7 LR12 sized ;;
    SET LR10 LR12 ;;
sized:
    SUB LR7 LR7 LR10 ; DEC LR9 1 ; DEC LR10 1 ;;
{% if periodic %}
    {% if group < 64 %} DEC LR10 1 ;; {% endif %}
    {% if group >= 64 %} SET LR15 LR10 ;; DEC LR15 1 ;; {% endif %}
    {% if phases > 1 %} SET LR13 CR0 ;; INC LR13 {{ group }} ;; {% endif %}
    {% for p in range(phases) %}
        {% if not loop.last %} BLT.S LR6 LR13 seed_{{ p }} ; INC LR13 {{ group }} ;;
        {% else %} B seed_{{ p }} ;; {% endif %}
    {% endfor %}
    {% for p in range(phases) %}
        {% set col = p * group %}
        {% set next = (col + step) % in0_d2 %}
        {% set prev = (col - step) % in0_d2 %}
        {% set dr = ((out0_d0 * out0_d1 + col) // in0_d2) * width + next // 128 - col // 128 %}
seed_{{ p }}:
    {% if group >= 64 %}
    // The remainder within a group is invariant across the gather.
    {% if col %} DEC LR6 {{ col }} ;; {% endif %}
    SET LR4 LR6 ;;
    {% if group == 64 %}
    SET LR3 LR4 ;;
    INC LR3 64 ;;
    {% endif %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; {{ delta('LR5', col // 128) }} LD.MULT R0 LR5 {{ cr.in0 }} ; B phase_{{ p }} ;;
phase_{{ p }}:
    MULT.EE {{ 'LR3' if col % 128 == 64 else 'LR4' }} CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM LR9 {{ cr.one }}.L ; INC LR9 1 ; {{ delta('LR5', dr) }} LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR9 LR15 phase_{{ next // group }} ;;
    SET LR6 {{ 'LR3' if next % 128 == 64 else 'LR4' }} ; B exit_{{ next // 128 }} ;;
    {% else %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; {{ delta('LR5', col // 128) }} {{ delta('LR6', prev % 128 - col) }} LD.MULT R0 LR5 {{ cr.in0 }} ; B phase_{{ p }} ;;
phase_{{ p }}:
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM LR9 {{ cr.one }}.L ; INC LR9 1 ; {{ delta('LR5', dr) }} {{ delta('LR6', col % 128 - prev % 128) }} LD.MULT R0 LR5 {{ cr.in0 }} ; BLT.S LR9 LR10 phase_{{ next // group }} ;;
    {{ delta('LR6', next % 128 - col % 128) }} B exit_{{ next // 128 }} ;;
    {% endif %}
    {% endfor %}
    {% if in0_d2 > 128 %}
exit_1:
    DEC LR5 1 ; INC LR6 128 ;;
    {% endif %}
exit_0:
{% else %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
element:
    SET LR3 LR5 ; SET LR4 LR6 ;;
lane_divide:
    LD.MULT R0 LR3 {{ cr.in0 }} ; BLT.S LR4 LR12 lane_ready ;;
    SUB LR4 LR4 LR12 ; INC LR3 1 ; B lane_divide ;;
lane_ready:
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM LR9 {{ cr.one }}.L ; INC LR9 1 ; ADD LR5 LR5 {{ cr.stride_rows }} ; ADD LR6 LR6 {{ cr.stride_rem }} ;;
    BLT.S LR6 {{ cr.in0_d2 }} no_carry ;;
    SUB LR6 LR6 {{ cr.in0_d2 }} ; INC LR5 {{ width }} ;;
no_carry:
    BLT.S LR9 LR10 element ;;
{% endif %}
    BEQ LR7 CR0 tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
    INC LR8 1 ; B chunk ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
    INC LR8 1 ; INC LR11 {{ out0_d0 }} ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.out0_d1 }} row ;;
    INC LR1 1 ;;
    BLT.S LR1 LR14 plane ;;
    HALT ;;
