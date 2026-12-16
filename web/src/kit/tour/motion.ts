import { useEffect, useRef, useState } from 'react';
import { actionSelector, bringIntoFreePart, isShown } from './reveal';

/**
 * The step's movements, one at a time: the card rises in; then its notch nudges toward the
 * section while the section's ring pulses; then, once the control a step invites the reader to try is at least half in
 * view, a pointer beside it and a halo on it. Nothing moves under reduced motion: everything stands in its resting,
 * pointing state at once.
 */

export type Motion = 'waiting' | 'run' | 'rest';

export const ENTRANCE_MS = 220;
const RING_MS = 1600 * 2;
const LATEST_START_MS = 5000;

export const tryControl = (action: string) => document.querySelector<HTMLElement>(actionSelector(action));

/** A control that is there to try: on the page, not greyed out, and not already open. */
export const toTry = (action: string) => {
  const el = tryControl(action);
  return isShown(el) && !el.matches(':disabled') && el.getAttribute('aria-expanded') !== 'true';
};

/** Brings a control into view and focuses it. */
export function bringToHand(el: HTMLElement, reduced: boolean) {
  bringIntoFreePart(el, reduced);
  el.focus({ preventScroll: true });
}

/** The card's try-it chip presses through here, so the pointer starts at once (useStepMotion registers it). */
export const pressers = new Map<string, () => void>();

/**
 * The ring and the notch after the card's entrance; for a step that invites an action, the pointer and the control's
 * halo once the control is at least half in view and the ring has played, or at once when the reader presses the
 * card's chip. A movement that has not started 5 seconds after the step opened appears at rest when its control comes
 * into view.
 */
export function useStepMotion(target: HTMLElement | null, action: string | undefined, reduced: boolean) {
  const [ring, setRing] = useState<Motion>('waiting');
  const [trying, setTrying] = useState<{ control: HTMLElement; motion: Motion } | null>(null);
  const started = useRef(0);

  useEffect(() => {
    if (!target) return;
    started.current = Date.now();
    const timer = window.setTimeout(
      () => {
        target.dataset.kitTourActive = 'true';
        if (reduced) target.dataset.kitMotion = 'rest';
        setRing(reduced ? 'rest' : 'run');
      },
      reduced ? 0 : ENTRANCE_MS,
    );
    return () => {
      window.clearTimeout(timer);
      delete target.dataset.kitTourActive;
      delete target.dataset.kitMotion;
      setRing('waiting');
    };
  }, [target, reduced]);

  useEffect(() => {
    if (!target || !action) return;
    let control: HTMLElement | null = null;
    let inView = typeof IntersectionObserver === 'undefined';
    let done = false;
    let observer: IntersectionObserver | null = null;
    const start = (motion: Motion) => {
      if (done || !control) return;
      done = true;
      control.dataset.kitTourTry = motion === 'run' ? 'true' : 'rest';
      setTrying({ control, motion });
    };
    // Once the reader has pressed the control, the pointer has done its work; the card's chip can bring it back
    const pressed = () => setTrying(null);
    const consider = () => {
      if (done || !control || !inView) return;
      const since = Date.now() - started.current;
      if (reduced || since >= LATEST_START_MS) start('rest');
      else if (since >= ENTRANCE_MS + RING_MS) start('run');
    };
    const find = window.setInterval(() => {
      // A control the page has taken away leaves nothing to point at
      if (control && !control.isConnected) {
        observer?.disconnect();
        control = null;
        done = false;
        inView = typeof IntersectionObserver === 'undefined';
        setTrying(null);
      }
      if (!control) {
        const el = tryControl(action);
        if (!isShown(el)) return;
        control = el;
        control.addEventListener('click', pressed);
        if (typeof IntersectionObserver !== 'undefined') {
          observer = new IntersectionObserver(
            (entries) => {
              inView = entries.some((e) => e.intersectionRatio >= 0.5);
              consider();
            },
            { threshold: 0.5 },
          );
          observer.observe(control);
        }
      }
      consider();
    }, 100);
    const press = () => {
      if (!control) control = tryControl(action);
      if (!control) return;
      bringToHand(control, reduced);
      const motion = reduced ? 'rest' : 'run';
      if (!done) start(motion);
      else setTrying({ control, motion });
    };
    pressers.set(action, press);
    return () => {
      window.clearInterval(find);
      observer?.disconnect();
      pressers.delete(action);
      if (control) {
        control.removeEventListener('click', pressed);
        delete control.dataset.kitTourTry;
      }
      setTrying(null);
    };
  }, [target, action, reduced]);

  return { ring, trying };
}
