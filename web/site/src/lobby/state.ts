import type { Friend, Hello, Match, Push } from "@moon/proto/gen";

export interface Lobby extends Hello {
  lastMatch: Match | null;
}

const withFriend = (friends: Friend[], friend: Friend) => [...friends.filter((f) => f.profile.id !== friend.profile.id), friend];

export function reduce(lobby: Lobby | null, push: Push): Lobby | null {
  if (push.type === "hello") return { ...push.data, lastMatch: lobby?.lastMatch ?? null };
  if (lobby === null) return null;
  switch (push.type) {
    case "profile":
      return { ...lobby, friends: lobby.friends.map((f) => (f.profile.id === push.data.id ? { ...f, profile: push.data } : f)) };
    case "friend":
      return { ...lobby, friends: withFriend(lobby.friends, push.data) };
    case "friend_removed":
      return { ...lobby, friends: lobby.friends.filter((f) => f.profile.id !== push.data) };
    case "room":
      return { ...lobby, room: push.data };
    case "room_left":
      return lobby.room?.code === push.data ? { ...lobby, room: null } : lobby;
    case "queue":
      return { ...lobby, queue: push.data };
    case "queue_left":
      return { ...lobby, queue: null };
    case "match_ready":
      return { ...lobby, match: push.data, room: null, queue: null, lastMatch: null };
    case "match_over":
      return { ...lobby, match: lobby.match?.match === push.data.id ? null : lobby.match, lastMatch: push.data };
  }
}
