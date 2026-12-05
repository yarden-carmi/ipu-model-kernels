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
{% set carry_rows = periodic and group < 64 and out0_d0 <= in0_d2 and out0_d0 * out0_d1 > 2 * in0_d2 %}
{% macro delta(reg, n) %}
    {% if n > 0 %} INC {{ reg }} {{ n }} ;
    {% elif n < 0 %} DEC {{ reg }} {{ -n }} ; {% endif %}
{% endmacro %}
{% set reshape_fast = in0_d2 == 240 and out0_d2 == 240 and out0_d0 * out0_d1 == 64 %}
{% if reshape_fast %}
{% macro gather(s, count, first=false) %}
  {% set todo = namespace(left=count) %}
  {% for i in range(count) %}
    {% if todo.left > 0 %}
      {% set col = s.phase * 16 %}
      {% set n = 2 if todo.left >= 2 and (s.phase < 4 or (s.phase >= 8 and s.phase <= 10)) else 1 %}
      {% set next = (col + 64 * n) % 240 %}
      {% set dr = ((col + 64 * n) // 240) * 2 + next // 128 - col // 128 %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 {{ 6 if n == 2 else 7 }} ; {% if not (first and i == 0) %} ADDBI LRD2 {{ s.diff }} ; ADDBI LRD4 {{ s.n }} ; {% endif %} {{ delta('LR7', dr) }} LD.MULT R0 LR7 {{ cr.in0 }} ;;
      {% set s.diff = next % 128 - col % 128 %}
      {% set s.n = n %}
      {% set s.phase = next // 16 %}
      {% set todo.left = todo.left - n %}
    {% endif %}
  {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
fast_plane:
    SET LR15 CR0 ; SET LR11 LR1 ;;
fast_row:
    SET LR7 CR0 ; SET LR6 LR11 ;;
{% for chunk in range(2) %}
    SET LR2 CR0 ; SET LR3 {{ cr.reshape_src }} ; SET LR4 CR0 ;;
    SET LR5 {{ cr.reshape_dst }} ; ADDB LRD2 LR6 ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
    SET LR10 CR0 ;; INC LR10 16 ;;
    {% for p in range(6) %}
    {% if not loop.last %} BLT.S LR6 LR10 fast_seed_{{ chunk }}_{{ p }} ; INC LR10 16 ;;
    {% else %} B fast_seed_{{ chunk }}_{{ p }} ;; {% endif %}
    {% endfor %}
    {% for p in range(6) %}
fast_seed_{{ chunk }}_{{ p }}:
    {% set s = namespace(phase=p, diff=0, n=0) %}
    {% set first_n = 2 if p < 4 else 1 %}
    {{ gather(s, first_n, true) }}
    SET LR9 CR0 ; SET LR10 CR0 ;; INC LR10 {{ 8 if chunk == 0 else 7 }} ;;
    {% set start_diff = s.diff %}{% set start_n = s.n %}
fast_cycle_{{ chunk }}_{{ p }}:
    {{ gather(s, 15) }}
    INC LR9 1 ;;
    {% if start_diff != s.diff or start_n != s.n %}
    BGE.S LR9 LR10 fast_cycle_done_{{ chunk }}_{{ p }} ;;
    {% if start_diff != s.diff %} ADDBI LRD2 {{ s.diff - start_diff }} ; {% endif %}
    {% if start_n != s.n %} ADDBI LRD4 {{ s.n - start_n }} ; {% endif %}
    B fast_cycle_{{ chunk }}_{{ p }} ;;
fast_cycle_done_{{ chunk }}_{{ p }}:
    {% else %}
    BLT.S LR9 LR10 fast_cycle_{{ chunk }}_{{ p }} ;;
    {% endif %}
    {{ gather(s, (128 if chunk == 0 else 112) - first_n - (120 if chunk == 0 else 105)) }}
    LD.MULT R0 LR8 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ 'CR15.L' if chunk == 0 else cr.tail ~ '.L' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; B fast_done_{{ chunk }} ;;
    {% endfor %}
fast_done_{{ chunk }}:
    INC LR8 1 ; {% if chunk == 0 %} SET LR6 LR11 {% endif %};;
    {% if chunk == 0 %} INC LR6 32 ;; {% endif %}
{% endfor %}
    INC LR11 {{ out0_d0 }} ; INC LR15 1 ;; BLT.S LR15 {{ cr.out0_d1 }} fast_row ;;
    INC LR1 1 ;; BLT.S LR1 LR14 fast_plane ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    SET LR12 CR0 ;;
    INC LR12 128 ;;
plane:
    SET LR2 CR0 ; SET LR11 LR1 ;;
{% if carry_rows %}
    SET LR15 CR0 ;;
{% endif %}
row:
{% if carry_rows %}
    SET LR5 LR15 ; SET LR6 LR11 ; SET LR7 {{ cr.out0_d2 }} ;;
{% else %}
    SET LR5 CR0 ; SET LR6 LR11 ; SET LR7 {{ cr.out0_d2 }} ;;
divide:
    BLT.S LR6 {{ cr.in0_d2 }} chunk ;;
    SUB LR6 LR6 {{ cr.in0_d2 }} ; INC LR5 {{ width }} ; B divide ;;
{% endif %}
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
{% if carry_rows %}
    BLT.S LR11 {{ cr.in0_d2 }} row_ready ;;
    SUB LR11 LR11 {{ cr.in0_d2 }} ; INC LR15 {{ width }} ;;
row_ready:
{% endif %}
    BLT.S LR2 {{ cr.out0_d1 }} row ;;
    INC LR1 1 ;;
    BLT.S LR1 LR14 plane ;;
    HALT ;;
{% endif %}
